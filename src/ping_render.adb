with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Text_IO;
with Ping_Parse;
with Tui.Buffer;
with Tui.Canvas;
with Tui.Geometry;
with Tui.Style;

package body Ping_Render is

   package Float_IO is new Ada.Text_IO.Float_IO (Float);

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

   procedure Render
     (F       : in out Tui.Terminal.Frame;
      Target  : String;
      Summary : Ping_Stats.Stats;
      Hist    : Ping_Stats.History)
   is
      Area : constant Tui.Geometry.Rect := Tui.Terminal.Area (F);
      W    : constant Natural := Natural (Area.Width);
      H    : constant Natural := Natural (Area.Height);
      X0   : constant Natural := Natural (Area.X);
      Y0   : constant Natural := Natural (Area.Y);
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

end Ping_Render;
