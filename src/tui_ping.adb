--  Tui_Ping: a small live ping monitor built on the tui library. Spawns the
--  system ping, parses its output, and draws a braille line graph plus
--  running statistics. Press q or Ctrl-C to quit.

with Ada.Command_Line;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Text_IO;
with GNAT.Expect;
with GNAT.OS_Lib;
with GNAT.Strings;
with Ping_Capture;
with Ping_Parse;
with Ping_Stats;
with Tui.Backends;
with Tui.Backends.ANSI;
with Tui.Buffer;
with Tui.Canvas;
with Tui.Geometry;
with Tui.Posix.Termios;
with Tui.Style;
with Tui.Terminal;

procedure Tui_Ping is

   use type GNAT.Expect.Expect_Match;
   use type GNAT.Strings.String_Access;

   package Float_IO is new Ada.Text_IO.Float_IO (Float);

   Default_Target : constant String := "1.1.1.1";
   Target         : constant String :=
     (if Ada.Command_Line.Argument_Count >= 1
      then Ada.Command_Line.Argument (1)
      else Default_Target);

   Header_Style : constant Tui.Style.Style :=
     (Fg        => Tui.Style.To_Optional
                     (Tui.Style.Named (Tui.Style.Light_Cyan)),
      Bg        => (Set => False),
      Underline => (Set => False),
      Modifiers => Tui.Style.With_Modifier
                     (Tui.Style.No_Modifiers, Tui.Style.Bold));

   Line_Style : constant Tui.Style.Style :=
     (Fg        => Tui.Style.To_Optional
                     (Tui.Style.Named (Tui.Style.Light_Green)),
      Bg        => (Set => False),
      Underline => (Set => False),
      Modifiers => Tui.Style.No_Modifiers);

   Lost_Style : constant Tui.Style.Style :=
     (Fg        => Tui.Style.To_Optional
                     (Tui.Style.Named (Tui.Style.Light_Red)),
      Bg        => (Set => False),
      Underline => (Set => False),
      Modifiers => Tui.Style.No_Modifiers);

   Footer_Style : constant Tui.Style.Style :=
     (Fg        => (Set => False),
      Bg        => (Set => False),
      Underline => (Set => False),
      Modifiers => Tui.Style.With_Modifier
                     (Tui.Style.No_Modifiers, Tui.Style.Dim));

   Summary : Ping_Stats.Stats;
   Hist    : Ping_Stats.History;

   function Img (N : Natural) return String;
   function Ms (V : Float) return String;

   function Img (N : Natural) return String is
     (Ada.Strings.Fixed.Trim
        (Natural'Image (N), Ada.Strings.Both));

   function Ms (V : Float) return String is
      Buf : String (1 .. 24);
   begin
      Float_IO.Put (Buf, V, Aft => 1, Exp => 0);
      return Ada.Strings.Fixed.Trim (Buf, Ada.Strings.Both);
   end Ms;

   procedure Render (F : in out Tui.Terminal.Frame);

   procedure Render (F : in out Tui.Terminal.Frame) is
      Area   : constant Tui.Geometry.Rect := Tui.Terminal.Area (F);
      W      : constant Natural := Natural (Area.Width);
      H      : constant Natural := Natural (Area.Height);
      X0     : constant Natural := Natural (Area.X);
      Y0     : constant Natural := Natural (Area.Y);
   begin
      if W < 4 or else H < 7 then
         return;
      end if;

      declare
         Chart_Rows : constant Natural := H - 6;
         Chart_Cols : constant Natural := W - 2;
         Count      : constant Natural := Ping_Stats.Length (Hist);
         Max_Ms     : constant Float :=
           Float'Max (Ping_Stats.Window_Max (Hist), 1.0);
         Shown      : constant Natural :=
           Natural'Min (Count, Chart_Cols);
         Canvas     : Tui.Canvas.Canvas :=
           Tui.Canvas.Create
             (Rows => Tui.Canvas.Dot_Size (Chart_Rows),
              Cols => Tui.Canvas.Dot_Size (Chart_Cols));
         Max_Dots   : constant Natural := Chart_Rows * 4;
         Prev_X     : Integer := -1;
         Prev_Y     : Integer := -1;
      begin
         Tui.Buffer.Set_String
           (F.B.all, Tui.Geometry.Coordinate (X0),
            Tui.Geometry.Coordinate (Y0),
            "TUI Ping Monitor  target: " & Target, Header_Style);

         for K in 0 .. Shown - 1 loop
            declare
               S : constant Ping_Parse.Sample :=
                 Ping_Stats.Element (Hist, Count - K);
               X : constant Natural := (Chart_Cols - 1) - K;
            begin
               if not S.Lost then
                  declare
                     Y : constant Natural :=
                       Max_Dots
                       - Natural (Float'Ceiling (S.Time_Ms / Max_Ms
                         * Float (Max_Dots)));
                     Dot_Y : constant Natural :=
                       Natural'Min (Y, Max_Dots - 1);
                     Dot_X : constant Integer := 2 * Integer (X);
                  begin
                     if Prev_X >= 0 then
                        Tui.Canvas.Draw_Line
                          (Canvas, Prev_X, Prev_Y, Dot_X, Integer (Dot_Y));
                     end if;
                     Prev_X := Dot_X;
                     Prev_Y := Integer (Dot_Y);
                  end;
               else
                  Prev_X := -1;
                  Prev_Y := -1;
               end if;
            end;
         end loop;

         --  One braille glyph is three UTF-8 bytes, so it goes in a cell
         --  symbol directly (Set_String is byte-per-cell, ASCII rule).
         for R in 0 .. Chart_Rows - 1 loop
            for C in 0 .. Chart_Cols - 1 loop
               Tui.Buffer.Set
                 (F.B.all,
                  Tui.Geometry.Coordinate (X0 + 1 + C),
                  Tui.Geometry.Coordinate (Y0 + 1 + R),
                  (Symbol => Tui.Buffer.Symbol_Strings.To_Bounded_String
                     (Tui.Canvas.To_Cell
                        (Canvas,
                         Tui.Canvas.Dot_Size (R + 1),
                         Tui.Canvas.Dot_Size (C + 1))),
                   Style  => Line_Style,
                   Skip   => False));
            end loop;
         end loop;

         --  Lost samples get a visible marker on the baseline.
         for K in 0 .. Shown - 1 loop
            declare
               S : constant Ping_Parse.Sample :=
                 Ping_Stats.Element (Hist, Count - K);
            begin
               if S.Lost then
                  Tui.Buffer.Set_String
                    (F.B.all,
                     Tui.Geometry.Coordinate
                       (X0 + 1 + (Chart_Cols - 1) - K),
                     Tui.Geometry.Coordinate (Y0 + Chart_Rows),
                     "x", Lost_Style);
               end if;
            end;
         end loop;

         Tui.Buffer.Set_String
           (F.B.all, Tui.Geometry.Coordinate (X0),
            Tui.Geometry.Coordinate (Y0 + H - 3),
            "sent " & Img (Summary.Sent) & "  lost " & Img (Summary.Lost)
            & "  min " & Ms (Summary.Min_Ms) & " ms");

         Tui.Buffer.Set_String
           (F.B.all, Tui.Geometry.Coordinate (X0),
            Tui.Geometry.Coordinate (Y0 + H - 2),
            "avg " & Ms (Summary.Avg_Ms) & " ms  max "
            & Ms (Summary.Max_Ms) & " ms  last " & Ms (Summary.Last_Ms)
            & " ms");

         Tui.Buffer.Set_String
           (F.B.all, Tui.Geometry.Coordinate (X0),
            Tui.Geometry.Coordinate (Y0 + H - 1),
            "q to quit", Footer_Style);
      end;
   end Render;

   Ping_Path    : GNAT.OS_Lib.String_Access :=
     GNAT.OS_Lib.Locate_Exec_On_Path ("ping");
   Arg_Interval : GNAT.OS_Lib.String_Access := new String'("-i");
   Arg_Count    : GNAT.OS_Lib.String_Access := new String'("1");
   Arg_Target   : GNAT.OS_Lib.String_Access := new String'(Target);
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
      Backend : constant Tui.Backends.Backend_Access :=
        new Tui.Backends.ANSI.ANSI_Backend;
      Term    : Tui.Terminal.Terminal :=
        Tui.Terminal.Create (Backend);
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
end Tui_Ping;