--  Tui_Ping: a small live ping monitor built on the tui library. Spawns the
--  system ping, parses its output, and draws a braille line graph plus
--  running statistics. Press q or Ctrl-C to quit.

with Ada.Calendar;
with Ada.Command_Line;
with Ada.Strings.Unbounded;
with Ada.Text_IO;
with GNAT.Expect;
with GNAT.OS_Lib;
with GNAT.Strings;
with Ping_Capture;
with Ping_CLI;
with Ping_Parse;
with Ping_Render;
with Ping_Stats;
with Tui.Backends;
with Tui.Backends.ANSI;
with Tui.Posix.Termios;
with Tui.Terminal;

procedure Tui_Ping is

   use type GNAT.Expect.Expect_Match;
   use type GNAT.Strings.String_Access;

   Default_Target : constant String := "1.1.1.1";
   Result         : Ping_CLI.Parse_Result;
   Target         : Ada.Strings.Unbounded.Unbounded_String;

begin
   declare
      Count : constant Natural := Ada.Command_Line.Argument_Count;
      Args  : Ping_CLI.String_List (1 .. Count);
   begin
      for I in 1 .. Count loop
         Args (I) :=
           Ada.Strings.Unbounded.To_Unbounded_String
             (Ada.Command_Line.Argument (I));
      end loop;
      Result := Ping_CLI.Parse (Args);
   end;

   case Result.Action is
      when Ping_CLI.Show_Help =>
         Ada.Text_IO.Put_Line (Ping_CLI.Help_Text);
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Success);
         return;
      when Ping_CLI.Show_Version =>
         Ada.Text_IO.Put_Line (Ping_CLI.Version_Text);
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Success);
         return;
      when Ping_CLI.Bad_Args =>
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "tui_ping: "
            & Ada.Strings.Unbounded.To_String (Result.Message));
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "Try 'tui-ping --help' for more information.");
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Exit_Status (2));
         return;
      when Ping_CLI.Run =>
         Target := Result.Target;
         if Ada.Strings.Unbounded.Length (Target) = 0 then
            Target :=
              Ada.Strings.Unbounded.To_Unbounded_String (Default_Target);
         end if;
   end case;

   declare
      Target_Str : constant String :=
        Ada.Strings.Unbounded.To_String (Target);

      Summary : Ping_Stats.Stats;
      Hist    : Ping_Stats.History;

      function Format_Interval (V : Float) return String;

      function Format_Interval (V : Float) return String is
         package Float_IO is new Ada.Text_IO.Float_IO (Float);
         Buf   : String (1 .. 32);
         Start : Natural := 0;
         Last  : Natural;
      begin
         Float_IO.Put (Buf, V, Aft => 6, Exp => 0);
         for I in Buf'Range loop
            if Start = 0 and then Buf (I) /= ' ' then
               Start := I;
            end if;
         end loop;
         Last := Buf'Last;
         while Start > 0 and then Last >= Start
           and then (Buf (Last) = '0' or else Buf (Last) = '.')
         loop
            Last := Last - 1;
         end loop;
         if Start = 0 or else Last < Start then
            return "0";
         end if;
         return Buf (Start .. Last);
      end Format_Interval;

      procedure Render (F : in out Tui.Terminal.Frame);

      procedure Render (F : in out Tui.Terminal.Frame) is
      begin
         Ping_Render.Render
           (F, Target_Str, Summary, Hist, Ada.Calendar.Clock,
            Result.Window_Seconds, Result.Y_Min, Result.Y_Max,
            Result.Interval_Seconds);
      end Render;

      Ping_Path    : GNAT.OS_Lib.String_Access :=
        GNAT.OS_Lib.Locate_Exec_On_Path ("ping");
      Arg_Interval : GNAT.OS_Lib.String_Access := new String'("-i");
      Arg_Count    : GNAT.OS_Lib.String_Access :=
        new String'(Format_Interval (Result.Interval_Seconds));
      Arg_Target   : GNAT.OS_Lib.String_Access := new String'(Target_Str);
      Args         : constant GNAT.OS_Lib.Argument_List :=
        [Arg_Interval, Arg_Count, Arg_Target];
      Process      : GNAT.Expect.Process_Descriptor;
      Spawned      : Boolean := False;
      Alive        : Boolean := True;
      Line         : String (1 .. 512);
      Last         : Natural;

      procedure Close_Ping;
      procedure Free_Args;

      procedure Close_Ping is
      begin
         if Spawned then
            begin
               GNAT.Expect.Close (Process);
            exception
               when others =>
                  null;
            end;
            Spawned := False;
         end if;
      end Close_Ping;

      procedure Free_Args is
      begin
         GNAT.OS_Lib.Free (Ping_Path);
         GNAT.OS_Lib.Free (Arg_Interval);
         GNAT.OS_Lib.Free (Arg_Count);
         GNAT.OS_Lib.Free (Arg_Target);
      end Free_Args;

   begin
      if Ping_Path = null then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error, "tui_ping: ping not found in PATH");
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
         Free_Args;
         return;
      end if;

      begin
         GNAT.Expect.Non_Blocking_Spawn
           (Process, Ping_Path.all, Args, Err_To_Out => True);
         Spawned := True;
      exception
         when GNAT.Expect.Invalid_Process =>
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "tui_ping: could not spawn " & Ping_Path.all);
            Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
            Free_Args;
            return;
      end;

      GNAT.Expect.Add_Filter
        (Process, Ping_Capture.Output_Filter'Access, GNAT.Expect.Output);

      declare
         --  Caller-owned stack backend: Terminal only keeps an access value
         --  to it and both live through this block, so there is no heap
         --  allocation to leak on exit.
         Backend : aliased Tui.Backends.ANSI.ANSI_Backend;
         Term    : Tui.Terminal.Terminal :=
           Tui.Terminal.Create (Backend'Unchecked_Access);
         Key     : Character;
      begin
         loop
            Term.Draw (Render'Access);

            --  Drain whatever the ping child wrote since the last frame. An
            --  empty pattern can match without consuming; ".+" cannot.
            declare
               Match : GNAT.Expect.Expect_Match;
            begin
               loop
                  begin
                     GNAT.Expect.Expect
                       (Process, Match, ".+", Timeout => 0);
                     exit when Match = GNAT.Expect.Expect_Timeout;
                  exception
                     when GNAT.Expect.Process_Died =>
                        Alive := False;
                        exit;
                  end;
                  if Match /= 1 then
                     Alive := False;
                     exit;
                  end if;
               end loop;
            end;

            while Ping_Capture.Pop_Line (Line, Last) loop
               declare
                  Found : Boolean;
                  S     : constant Ping_Parse.Sample :=
                    Ping_Parse.Parse_Line (Line (1 .. Last), Found);
               begin
                  if Found then
                     Ping_Stats.Add (Summary, S);
                     Ping_Stats.Push (Hist, S);
                  end if;
               end;
            end loop;

            exit when not Alive;

            case Tui.Posix.Termios.Read_Byte (Key) is
               when Tui.Posix.Termios.No_Data =>
                  null;
               when Tui.Posix.Termios.End_Of_File
                  | Tui.Posix.Termios.Io_Error =>
                  exit;
               when Tui.Posix.Termios.Byte_Ready =>
                  exit when Key = 'q'
                    or else Key = Character'Val (16#03#);
            end case;
         end loop;
      end;

      Close_Ping;
      Free_Args;
   exception
      when others =>
         Close_Ping;
         Free_Args;
         raise;
   end;
end Tui_Ping;
