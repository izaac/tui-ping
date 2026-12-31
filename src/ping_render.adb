with Ada.Calendar.Formatting;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Text_IO;
with Ping_Parse;
with Tui.Buffer;
with Tui.Canvas;
with Tui.Geometry;
with Tui.Style;

package body Ping_Render is

   use type Ada.Calendar.Time;

   package Float_IO is new Ada.Text_IO.Float_IO (Float);

   Glyph_Vertical : constant String :=
     Character'Val (16#E2#) & Character'Val (16#94#)
     & Character'Val (16#82#);
   Glyph_Corner : constant String :=
     Character'Val (16#E2#) & Character'Val (16#94#)
     & Character'Val (16#94#);
   Glyph_Horizontal : constant String :=
     Character'Val (16#E2#) & Character'Val (16#94#)
     & Character'Val (16#80#);

   Header_Style : constant Tui.Style.Style :=
     (Fg        => Tui.Style.To_Optional
                     (Tui.Style.Named (Tui.Style.Light_Cyan)),
      Bg        => (Set => False),
      Underline => (Set => False),
      Modifiers => Tui.Style.With_Modifier
                     (Tui.Style.No_Modifiers, Tui.Style.Bold));

   Stats_Style : constant Tui.Style.Style :=
     (Fg        => Tui.Style.To_Optional
                     (Tui.Style.Named (Tui.Style.Light_Green)),
      Bg        => (Set => False),
      Underline => (Set => False),
      Modifiers => Tui.Style.No_Modifiers);

   Line_Style : constant Tui.Style.Style :=
     (Fg        => Tui.Style.To_Optional
                     (Tui.Style.Named (Tui.Style.Light_Green)),
      Bg        => (Set => False),
      Underline => (Set => False),
      Modifiers => Tui.Style.No_Modifiers);

   Axis_Style : constant Tui.Style.Style :=
     (Fg        => Tui.Style.To_Optional
                     (Tui.Style.Named (Tui.Style.Dark_Gray)),
      Bg        => (Set => False),
      Underline => (Set => False),
      Modifiers => Tui.Style.No_Modifiers);

   function Img (N : Natural) return String;
   function Ms3 (V : Float) return String;
   function Image_Time (T : Ada.Calendar.Time) return String;

   procedure Put_Glyph
     (B     : in out Tui.Buffer.Buffer;
      Abs_X : Natural;
      Abs_Y : Natural;
      Glyph : String;
      Style : Tui.Style.Style);

   function Img (N : Natural) return String is
     (Ada.Strings.Fixed.Trim
        (Natural'Image (N), Ada.Strings.Both));

   function Ms3 (V : Float) return String is
      Buf : String (1 .. 24);
   begin
      Float_IO.Put (Buf, V, Aft => 3, Exp => 0);
      return Ada.Strings.Fixed.Trim (Buf, Ada.Strings.Both);
   end Ms3;

   function Image_Time (T : Ada.Calendar.Time) return String is
      S : constant String := Ada.Calendar.Formatting.Image (T);
   begin
      if S'Length >= 8 then
         return S (S'Last - 7 .. S'Last);
      end if;
      return S;
   end Image_Time;

   procedure Put_Glyph
     (B     : in out Tui.Buffer.Buffer;
      Abs_X : Natural;
      Abs_Y : Natural;
      Glyph : String;
      Style : Tui.Style.Style)
   is
   begin
      Tui.Buffer.Set
        (B,
         Tui.Geometry.Coordinate (Abs_X),
         Tui.Geometry.Coordinate (Abs_Y),
         (Symbol => Tui.Buffer.Symbol_Strings.To_Bounded_String (Glyph),
          Style  => Style,
          Skip   => False));
   end Put_Glyph;

   procedure Render
     (F                : in out Tui.Terminal.Frame;
      Target           : String;
      Summary          : Ping_Stats.Stats;
      Hist             : Ping_Stats.History;
      Now              : Ada.Calendar.Time;
      Window_Seconds   : Positive := 30;
      Y_Min            : Float := 0.0;
      Y_Max            : Float := 0.0;
      Interval_Seconds : Float := 1.0)
   is
      Area : constant Tui.Geometry.Rect := Tui.Terminal.Area (F);
      W    : constant Natural := Natural (Area.Width);
      H    : constant Natural := Natural (Area.Height);
      X0   : constant Natural := Natural (Area.X);
      Y0   : constant Natural := Natural (Area.Y);
   begin
      if W < 40 or else H < 12 then
         --  Minimal fallback: target only, clipped to whatever row 0 has.
         if W >= 1 and then H >= 1 then
            Tui.Buffer.Set_String
              (F.B.all, Tui.Geometry.Coordinate (X0),
               Tui.Geometry.Coordinate (Y0), Target, Header_Style);
         end if;
         return;
      end if;

      --  Row 0: target left, stats right-aligned, dropping fields in
      --  priority order rather than letting the two collide.
      declare
         Left_Len : constant Natural := Target'Length;
         Last_S   : constant String :=
           "last " & Ms3 (Summary.Last_Ms) & "ms";
         No_TO    : constant String :=
           Last_S & "  min " & Ms3 (Summary.Min_Ms) & "ms  max "
           & Ms3 (Summary.Max_Ms) & "ms  avg "
           & Ms3 (Summary.Avg_Ms) & "ms";
         No_Jtr   : constant String :=
           No_TO & "  t/o " & Img (Summary.Lost);
         No_P95   : constant String :=
           No_TO & "  jtr " & Ms3 (Ping_Stats.Jitter (Hist)) & "ms"
           & "  t/o " & Img (Summary.Lost);
         Full     : constant String :=
           No_TO & "  jtr " & Ms3 (Ping_Stats.Jitter (Hist)) & "ms"
           & "  p95 " & Ms3 (Ping_Stats.P95 (Hist)) & "ms"
           & "  t/o " & Img (Summary.Lost);

         function Choose (L : Natural) return String;
         function Choose (L : Natural) return String is
         begin
            if L + 1 + Full'Length <= W then
               return Full;
            elsif L + 1 + No_P95'Length <= W then
               return No_P95;
            elsif L + 1 + No_Jtr'Length <= W then
               return No_Jtr;
            elsif L + 1 + No_TO'Length <= W then
               return No_TO;
            elsif L + 1 + Last_S'Length <= W then
               return Last_S;
            else
               return "";
            end if;
         end Choose;

         Stats_Text : constant String := Choose (Left_Len);
      begin
         Tui.Buffer.Set_String
           (F.B.all, Tui.Geometry.Coordinate (X0),
            Tui.Geometry.Coordinate (Y0), Target, Header_Style);

         if Stats_Text'Length > 0 then
            declare
               Start_X : constant Natural :=
                 Natural'Max
                   (X0 + Left_Len + 1,
                    X0 + W - Stats_Text'Length);
            begin
               if Start_X < X0 + W then
                  Tui.Buffer.Set_String
                    (F.B.all, Tui.Geometry.Coordinate (Start_X),
                     Tui.Geometry.Coordinate (Y0), Stats_Text,
                     Stats_Style);
               end if;
            end;
         end if;
      end;

      --  Graph frame: y-axis gutter, plot, x-axis edge and time labels.
      declare
         Graph_Rows : constant Natural := H - 3;
         Auto_Max   : constant Float :=
           Float'Max (Ping_Stats.Window_Max (Hist), 1.0);
         Eff_Max    : constant Float :=
           (if Y_Max > 0.0 then Y_Max else Auto_Max);
         Eff_Min    : Float := Y_Min;
         Span       : Float;
      begin
         if Eff_Min < 0.0 or else Eff_Min >= Eff_Max then
            Eff_Min := 0.0;
         elsif Eff_Min > Eff_Max - 0.001 then
            Eff_Min := Eff_Max - 0.001;
            if Eff_Min < 0.0 then
               Eff_Min := 0.0;
            end if;
         end if;
         Span := Eff_Max - Eff_Min;
         if not (Span > 0.0) then
            Eff_Min := 0.0;
            Span := Eff_Max;
         end if;

         declare
            Top_Label  : constant String := Ms3 (Eff_Max) & "ms";
            Gutter_W   : constant Natural := Top_Label'Length;
            Axis_Col   : constant Natural := X0 + Gutter_W;
            Plot_Start : constant Natural := Axis_Col + 2;
            Plot_Cols  : constant Natural :=
              (if W > Gutter_W + 2 then W - Gutter_W - 2 else 0);
            N_Ticks    : constant Natural :=
              Natural'Max
                (2, Natural'Min (7, Graph_Rows / 2));
            Axis_Row   : constant Natural := Y0 + H - 2;
            Time_Row   : constant Natural := Y0 + H - 1;
         begin
            for R in 0 .. Graph_Rows - 1 loop
               Put_Glyph
                 (F.B.all, Axis_Col, Y0 + 1 + R,
                  Glyph_Vertical, Axis_Style);
            end loop;

            for K in 0 .. N_Ticks - 1 loop
               declare
                  Tick_Row : constant Natural :=
                    Natural (Float'Rounding
                      (Float (K * (Graph_Rows - 1))
                       / Float (N_Ticks - 1)));
                  Value    : constant Float :=
                    Eff_Min
                    + Span * (1.0 - Float (K) / Float (N_Ticks - 1));
                  Label    : constant String := Ms3 (Value) & "ms";
                  Label_X  : constant Natural :=
                    (if Label'Length <= Gutter_W
                     then Axis_Col - Label'Length
                     else X0);
               begin
                  Tui.Buffer.Set_String
                    (F.B.all, Tui.Geometry.Coordinate (Label_X),
                     Tui.Geometry.Coordinate (Y0 + 1 + Tick_Row),
                     Label, Axis_Style);
               end;
            end loop;

            if Plot_Cols > 1 and then Graph_Rows > 0 then
               declare
                  Canvas : Tui.Canvas.Canvas :=
                    Tui.Canvas.Create
                      (Rows => Tui.Canvas.Dot_Size (Graph_Rows),
                       Cols => Tui.Canvas.Dot_Size (Plot_Cols));
                  Max_Dots : constant Natural := Graph_Rows * 4;
                  Count    : constant Natural := Ping_Stats.Length (Hist);
                  K_Limit  : constant Natural :=
                    Natural'Min (Count, Ping_Stats.Max_Window);
                  K_Last   : Integer := -1;
                  Prev_X   : Integer := -1;
                  Prev_Y   : Integer := -1;
               begin
                  if Interval_Seconds > 0.0 then
                     for K in 0 .. K_Limit - 1 loop
                        if Float (K) * Interval_Seconds
                          < Float (Window_Seconds)
                        then
                           K_Last := K;
                        else
                           exit;
                        end if;
                     end loop;
                  end if;

                  if K_Last >= 0 then
                     --  Oldest visible age first so segments run left to
                     --  right.
                     for K in reverse 0 .. K_Last loop
                        declare
                           S   : constant Ping_Parse.Sample :=
                             Ping_Stats.Element (Hist, Count - K);
                           Age : constant Float :=
                             Float (K) * Interval_Seconds;
                        begin
                           if S.Lost then
                              Prev_X := -1;
                              Prev_Y := -1;
                           else
                              declare
                                 Frac  : constant Float :=
                                   (if Interval_Seconds = 1.0
                                    then Float (Window_Seconds - K)
                                      / Float (Window_Seconds)
                                    else (Float (Window_Seconds) - Age)
                                      / Float (Window_Seconds));
                                 Dot_X : constant Integer :=
                                   Integer'Max
                                     (0,
                                      Integer'Min
                                        (2 * Integer (Plot_Cols) - 1,
                                         Integer
                                           (Float'Rounding
                                              (Frac
                                               * Float
                                                   (2 * Plot_Cols - 1)))));
                                 Frac_Y : constant Float :=
                                   (if Span > 0.0
                                    then (S.Time_Ms - Eff_Min) / Span
                                    else 0.0);
                                 Clamped : constant Float :=
                                   Float'Max (0.0, Float'Min (1.0, Frac_Y));
                                 Raw_Y : constant Float :=
                                   Float (Max_Dots)
                                   - Float'Ceiling
                                       (Clamped * Float (Max_Dots));
                                 Dot_Y : constant Integer :=
                                   Integer'Max
                                     (0,
                                      Integer'Min
                                        (Integer (Max_Dots) - 1,
                                         Integer (Raw_Y)));
                              begin
                                 if Prev_X >= 0 then
                                    Tui.Canvas.Draw_Line
                                      (Canvas, Prev_X, Prev_Y,
                                       Dot_X, Dot_Y);
                                 end if;
                                 Prev_X := Dot_X;
                                 Prev_Y := Dot_Y;
                              end;
                           end if;
                        end;
                     end loop;
                  end if;

                  for R in 0 .. Graph_Rows - 1 loop
                     for C in 0 .. Plot_Cols - 1 loop
                        Put_Glyph
                          (F.B.all, Plot_Start + C, Y0 + 1 + R,
                           Tui.Canvas.To_Cell
                             (Canvas,
                              Tui.Canvas.Dot_Size (R + 1),
                              Tui.Canvas.Dot_Size (C + 1)),
                           Line_Style);
                     end loop;
                  end loop;
               end;
            end if;

            Put_Glyph
              (F.B.all, Axis_Col, Axis_Row, Glyph_Corner, Axis_Style);
            for C in Axis_Col + 1 .. X0 + W - 1 loop
               Put_Glyph
                 (F.B.all, C, Axis_Row, Glyph_Horizontal, Axis_Style);
            end loop;

            declare
               Start_Text : constant String :=
                 Image_Time (Now - Duration (Window_Seconds));
               Mid_Text   : constant String :=
                 Image_Time (Now - Duration (Window_Seconds / 2));
               End_Text   : constant String := Image_Time (Now);
            begin
               Tui.Buffer.Set_String
                 (F.B.all, Tui.Geometry.Coordinate (Plot_Start),
                  Tui.Geometry.Coordinate (Time_Row), Start_Text,
                  Axis_Style);

               if Plot_Cols > 8 then
                  declare
                     Mid_X : constant Natural :=
                       Natural'Min
                         (Plot_Start + (Plot_Cols - 8) / 2,
                          X0 + W - 8);
                     End_X : constant Natural := X0 + W - 8;
                  begin
                     Tui.Buffer.Set_String
                       (F.B.all, Tui.Geometry.Coordinate (Mid_X),
                        Tui.Geometry.Coordinate (Time_Row), Mid_Text,
                        Axis_Style);
                     Tui.Buffer.Set_String
                       (F.B.all, Tui.Geometry.Coordinate (End_X),
                        Tui.Geometry.Coordinate (Time_Row), End_Text,
                        Axis_Style);
                  end;
               end if;
            end;
         end;
      end;
   end Render;

end Ping_Render;
