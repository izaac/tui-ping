with Ada.Command_Line;
with Ada.Real_Time;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Text_IO;
with Capture_Filter;
with GNAT.Expect;
with GNAT.OS_Lib;

procedure Pty_Driver is
   use type Ada.Real_Time.Time;
   use type GNAT.Expect.Expect_Match;

   Target : constant String :=
     (if Ada.Command_Line.Argument_Count >= 2
      then Ada.Command_Line.Argument (2)
      else "127.0.0.1");
   Header : constant String := Target;
   Stats  : constant String := "last";

   T0 : constant Ada.Real_Time.Time := Ada.Real_Time.Clock;
   Deadline : constant Ada.Real_Time.Time :=
     T0 + Ada.Real_Time.To_Time_Span (40.0);

   Failures : Natural := 0;

   procedure Report (Pass : Boolean; Label : String) is
   begin
      if Pass then
         Ada.Text_IO.Put_Line ("PASS: " & Label);
      else
         Ada.Text_IO.Put_Line ("FAIL: " & Label);
         Failures := Failures + 1;
      end if;
   end Report;

   ESC_Char : constant Character := Character'Val (27);
   Alt_Enter : constant String := ESC_Char & "[?1049h";
   Alt_Leave : constant String := ESC_Char & "[?1049l";
   Cur_Hide  : constant String := ESC_Char & "[?25l";
   Cur_Show  : constant String := ESC_Char & "[?25h";

   function Contains (Haystack, Needle : String) return Boolean is
   begin
      return Ada.Strings.Fixed.Index (Haystack, Needle) > 0;
   end Contains;

   --  Any UTF-8 braille glyph (U+2800..U+28FF): E2 A0..A3 80..BF.
   function Contains_Braille (S : String) return Boolean is
   begin
      for I in S'First .. S'Last - 2 loop
         if S (I) = Character'Val (16#E2#)
           and then S (I + 1) in Character'Val (16#A0#)
             .. Character'Val (16#A3#)
           and then S (I + 2) in Character'Val (16#80#)
             .. Character'Val (16#BF#)
         then
            return True;
         end if;
      end loop;
      return False;
   end Contains_Braille;

   --  The cell-diff backend positions each character with a cursor escape,
   --  so text appears as T<esc>[..m U<esc>[..m ... rather than one
   --  contiguous run. Build a pattern allowing ANSI escapes before each
   --  character of the literal text.
   function Pattern_For (Text : String) return String is
      Sep : constant String :=
        "(" & ESC_Char & "\[[0-9;?]*[A-Za-z])*";
      Result : String (1 .. Text'Length * (Sep'Length + 1)) := (others => ' ');
      Pos : Natural := 0;
   begin
      for C of Text loop
         Result (Pos + 1 .. Pos + Sep'Length) := Sep;
         Pos := Pos + Sep'Length;
         Result (Pos + 1) := C;
         Pos := Pos + 1;
      end loop;
      return Result (1 .. Pos);
   end Pattern_For;

   Process : GNAT.Expect.Process_Descriptor;
   Spawned : Boolean := False;
   Died    : Boolean := False;
   Header_Matched : Boolean := False;
   Stats_Matched  : Boolean := False;
   Drained : Boolean := False;
   Status  : Integer := -1;

   procedure Safe_Close is
   begin
      if Spawned then
         begin
            GNAT.Expect.Close (Process, Status);
         exception
            when others =>
               Status := -1;
         end;
         Spawned := False;
      end if;
   end Safe_Close;

begin
   if Ada.Command_Line.Argument_Count < 1 then
      Ada.Text_IO.Put_Line ("FAIL: subject path argument required");
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      return;
   end if;

   declare
      function Bridge_Path return String is
         Cmd : constant String := Ada.Command_Line.Command_Name;
         Last_Slash : Natural := 0;
      begin
         for I in reverse Cmd'Range loop
            if Cmd (I) = '/' then
               Last_Slash := I;
               exit;
            end if;
         end loop;
         if Last_Slash = 0 then
            return "pty_bridge";
         else
            return Cmd (Cmd'First .. Last_Slash) & "pty_bridge";
         end if;
      end Bridge_Path;

      Count : constant Natural := Ada.Command_Line.Argument_Count;
      Args  : GNAT.OS_Lib.Argument_List (1 .. Count);
   begin
      --  The bridge provides a real pty for the subject; GNAT.Expect only
      --  pipes stdio, so a direct spawn would leave the subject without a
      --  tty and with a 0x0 window size.
      for I in 1 .. Count loop
         Args (I) := new String'(Ada.Command_Line.Argument (I));
      end loop;

      GNAT.Expect.Non_Blocking_Spawn
        (Process, Bridge_Path, Args, Err_To_Out => True);
      Spawned := True;

      for I in Args'Range loop
         GNAT.OS_Lib.Free (Args (I));
      end loop;

      GNAT.Expect.Add_Filter
        (Process, Capture_Filter.Filter'Access, GNAT.Expect.Output);
      Capture_Filter.Reset;

      --  Match header within 10 s.
      begin
         declare
            Match : GNAT.Expect.Expect_Match;
         begin
            GNAT.Expect.Expect
              (Process, Match, Pattern_For (Header), Timeout => 10_000);
            Header_Matched := Match = 1;
         end;
      exception
         when GNAT.Expect.Process_Died =>
            Died := True;
      end;
      Report (Header_Matched, "header matched: " & Header);

      --  Match stats ("sent") within 10 s.
      if not Died and then Header_Matched then
         begin
            declare
               Match : GNAT.Expect.Expect_Match;
            begin
               GNAT.Expect.Expect
                 (Process, Match, Pattern_For (Stats), Timeout => 10_000);
               Stats_Matched := Match = 1;
            end;
         exception
            when GNAT.Expect.Process_Died =>
               Died := True;
         end;
      end if;
      Report (Stats_Matched, "stats matched: " & Stats);

      --  Wait for at least one latency sample so the braille line graph is
      --  drawn. Loopback ping replies within about a second.
      if not Died and then Stats_Matched then
         declare
            Wait_End : constant Ada.Real_Time.Time :=
              Ada.Real_Time.Clock + Ada.Real_Time.To_Time_Span (8.0);
         begin
            while not Died
              and then Ada.Real_Time.Clock < Wait_End
              and then not Contains_Braille (Capture_Filter.Captured)
            loop
               declare
                  Match : GNAT.Expect.Expect_Match;
               begin
                  begin
                     GNAT.Expect.Expect
                       (Process, Match, ".+", Timeout => 200);
                  exception
                     when GNAT.Expect.Process_Died =>
                        Died := True;
                  end;
               end;
            end loop;
         end;
      end if;
      Report
        (Contains_Braille (Capture_Filter.Captured),
         "braille line graph rendered");

      --  Send quit key, then drain until the child dies or the deadline
      --  passes between drain iterations. The deadline bounds the loop,
      --  not individual Expect calls (each uses a 200 ms timeout).
      if not Died then
         begin
            GNAT.Expect.Send (Process, "q", Add_LF => False);
         exception
            when others =>
               null;
         end;

         while not Died
           and then Ada.Real_Time.Clock < Deadline
         loop
            declare
               Match : GNAT.Expect.Expect_Match;
            begin
               begin
                  GNAT.Expect.Expect
                    (Process, Match, ".+", Timeout => 200);
               exception
                  when GNAT.Expect.Process_Died =>
                     Died := True;
               end;
            end;
         end loop;
         Drained := Died;
      end if;

      Safe_Close;

      Report
        (Drained,
         "child exited before watchdog deadline");
      Report
        (Status = 0,
         "exit status 0 (got " & Integer'Image (Status) & ")");

      declare
         Captured : constant String := Capture_Filter.Captured;
      begin
         Report
           (Contains (Captured, Alt_Enter),
            "captured ESC[?1049h (alt screen enter)");
         Report
           (Contains (Captured, Alt_Leave),
            "captured ESC[?1049l (alt screen leave)");
         Report
           (Contains (Captured, Cur_Hide),
            "captured ESC[?25l (cursor hide)");
         Report
           (Contains (Captured, Cur_Show),
            "captured ESC[?25h (cursor show)");
      end;

      --  Orphan teardown regression: the subject leader exits 0 while a
      --  grandchild sleeper ignores SIGHUP and keeps the pty slave open.
      --  Closing the bridge's stdin must tear the whole subject process
      --  group down within 5 s, exit 0, and leave no surviving sleeper.
      declare
         Orphan : GNAT.Expect.Process_Descriptor;
         Orphan_Args : GNAT.OS_Lib.Argument_List (1 .. 3);
         Orphan_Died : Boolean := False;
         Orphan_Status : Integer := -1;
         Orphan_Deadline : Ada.Real_Time.Time;
         No_Orphan : Boolean := False;
         Orphan_Pass : Boolean;

         --  Bracket the dot in the pgrep/pkill pattern so neither tool
         --  matches its own command line, and the marker stays unique.
         Pgrep_Pattern : constant String := "sleep 31[.]5";
         Marker : constant String := "sleep 31.5";

         --  Spawn pgrep via GNAT.Expect and require it to exit cleanly with
         --  matching output. A killed or timed-out pgrep never counts.
         function Pgrep_Finds (Flag, Value : String) return Boolean is
            Pgrep : GNAT.Expect.Process_Descriptor;
            Pgrep_Args : GNAT.OS_Lib.Argument_List (1 .. 2);
            Pgrep_Status : Integer := -1;
            Pgrep_Died : Boolean := False;
            Pgrep_Saw_Output : Boolean := False;
            Pgrep_Deadline : Ada.Real_Time.Time;
         begin
            Pgrep_Args (1) := new String'(Flag);
            Pgrep_Args (2) := new String'(Value);
            GNAT.Expect.Non_Blocking_Spawn
              (Pgrep, "pgrep", Pgrep_Args, Err_To_Out => True);
            Pgrep_Deadline := Ada.Real_Time.Clock
              + Ada.Real_Time.To_Time_Span (3.0);
            while not Pgrep_Died
              and then Ada.Real_Time.Clock < Pgrep_Deadline
            loop
               declare
                  Match : GNAT.Expect.Expect_Match;
               begin
                  begin
                     GNAT.Expect.Expect
                       (Pgrep, Match, ".+", Timeout => 200);
                     Pgrep_Saw_Output := True;
                  exception
                     when GNAT.Expect.Process_Died =>
                        Pgrep_Died := True;
                  end;
               end;
            end loop;
            begin
               GNAT.Expect.Close (Pgrep, Pgrep_Status);
            exception
               when others =>
                  Pgrep_Status := -1;
            end;
            return Pgrep_Died
              and then Pgrep_Saw_Output
              and then Pgrep_Status = 0;
         end Pgrep_Finds;
      begin
         Orphan_Args (1) := new String'("sh");
         Orphan_Args (2) := new String'("-c");
         Orphan_Args (3) :=
           new String'("trap """" HUP; sleep 31.5 & exit 0");

         GNAT.Expect.Non_Blocking_Spawn
           (Orphan, Bridge_Path, Orphan_Args, Err_To_Out => True);

         for I in Orphan_Args'Range loop
            GNAT.OS_Lib.Free (Orphan_Args (I));
         end loop;

         --  Wait until the bridge has reaped the leader sh (exit 0) and the
         --  orphaned sleeper is running, so teardown starts from a fixed
         --  state instead of racing the shell's fork.
         declare
            Leader_Pid : constant String :=
              Ada.Strings.Fixed.Trim
                (GNAT.Expect.Get_Pid (Orphan)'Image, Ada.Strings.Both);
            Wait_Deadline : Ada.Real_Time.Time;
         begin
            Wait_Deadline := Ada.Real_Time.Clock
              + Ada.Real_Time.To_Time_Span (3.0);
            while Ada.Real_Time.Clock < Wait_Deadline
              and then (Pgrep_Finds ("-P", Leader_Pid)
                        or else not Pgrep_Finds ("-f", Pgrep_Pattern))
            loop
               null;
            end loop;
         end;

         --  The bridge reaps the leader on its 50 ms poll slice; give it
         --  a safe margin so teardown starts with child_done already set.
         delay 0.2;

         --  Close_Input exists in GNAT.Expect but sits in its private part,
         --  so close the public input pipe descriptor directly: the write
         --  end of the bridge's stdin closes and the bridge sees EOF.
         GNAT.OS_Lib.Close (GNAT.Expect.Get_Input_Fd (Orphan));

         Orphan_Deadline := Ada.Real_Time.Clock
           + Ada.Real_Time.To_Time_Span (5.0);
         while not Orphan_Died
           and then Ada.Real_Time.Clock < Orphan_Deadline
         loop
            declare
               Match : GNAT.Expect.Expect_Match;
            begin
               begin
                  GNAT.Expect.Expect
                    (Orphan, Match, ".+", Timeout => 200);
               exception
                  when GNAT.Expect.Process_Died =>
                     Orphan_Died := True;
               end;
            end;
         end loop;

         if not Orphan_Died then
            --  Old bridge hung here (unbounded drain with orphan holding the
            --  pty slave). Bound cleanup by killing the bridge outright.
            begin
               GNAT.Expect.Send_Signal (Orphan, 9);
            exception
               when others =>
                  null;
            end;
         end if;

         begin
            GNAT.Expect.Close (Orphan, Orphan_Status);
         exception
            when others =>
               Orphan_Status := -1;
         end;

         No_Orphan := not Pgrep_Finds ("-f", Pgrep_Pattern);

         Orphan_Pass := Orphan_Died
           and then Orphan_Status = 0
           and then No_Orphan;

         if not Orphan_Pass then
            Ada.Text_IO.Put_Line
              ("  detail: died=" & Boolean'Image (Orphan_Died)
               & " status=" & Integer'Image (Orphan_Status)
               & " surviving=" & Boolean'Image (not No_Orphan));
            --  Leave no leftover sleeper behind for reruns.
            declare
               Kill : GNAT.Expect.Process_Descriptor;
               Kill_Args : GNAT.OS_Lib.Argument_List (1 .. 2);
               Kill_Status : Integer := -1;
               Kill_Died : Boolean := False;
               Kill_Deadline : Ada.Real_Time.Time;
            begin
               Kill_Args (1) := new String'("-f");
               Kill_Args (2) := new String'(Pgrep_Pattern);
               GNAT.Expect.Non_Blocking_Spawn
                 (Kill, "pkill", Kill_Args, Err_To_Out => True);
               Kill_Deadline := Ada.Real_Time.Clock
                 + Ada.Real_Time.To_Time_Span (3.0);
               while not Kill_Died
                 and then Ada.Real_Time.Clock < Kill_Deadline
               loop
                  declare
                     Match : GNAT.Expect.Expect_Match;
                  begin
                     begin
                        GNAT.Expect.Expect
                          (Kill, Match, ".+", Timeout => 200);
                     exception
                        when GNAT.Expect.Process_Died =>
                           Kill_Died := True;
                     end;
                  end;
               end loop;
               begin
                  GNAT.Expect.Close (Kill, Kill_Status);
               exception
                  when others =>
                     null;
               end;
            end;
         end if;

         Report
           (Orphan_Pass,
            "orphan teardown: bridge exits 0 within 5 s, no '"
            & Marker & "' left");
      end;

      if Failures = 0 then
         Ada.Text_IO.Put_Line ("RESULT: PASS");
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Success);
      else
         Ada.Text_IO.Put_Line
           ("RESULT: FAIL (" & Natural'Image (Failures)
            & " check(s) failed)");
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      end if;
   end;
end Pty_Driver;
