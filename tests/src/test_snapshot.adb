with Ada.Calendar;
with Ada.Calendar.Formatting;
with Ada.Directories;
with Ada.Strings.Fixed;
with AUnit.Assertions;
with Ping_Parse;
with Ping_Render;
with Ping_Stats;
with Tui.Buffer;
with Tui.Geometry;
with Tui.Terminal;
with Tui.Testing;

package body Test_Snapshot is
   use AUnit.Assertions;

   Fixture_Summary : Ping_Stats.Stats;
   Fixture_Hist    : Ping_Stats.History;
   Fixture_Now     : constant Ada.Calendar.Time :=
     Ada.Calendar.Formatting.Time_Of (2026, 12, 31, 12, 0, 0);

   procedure Draw_Ping (F : in out Tui.Terminal.Frame) is
   begin
      --  Fixed clock and 30 s window make the time labels and sample ages
      --  deterministic: with 40 samples only ages 0 .. 29 (seq 11 .. 40)
      --  are shown, so both losses (seq 12 age 28, seq 31 age 9) stay
      --  visible as gaps in the line.
      Ping_Render.Render
        (F, "example.com", Fixture_Summary, Fixture_Hist,
         Fixture_Now, 30);
   end Draw_Ping;

   procedure Draw_Ping_Bounds (F : in out Tui.Terminal.Frame) is
   begin
      --  Fixed bounds and a 10 s window make the y and x labels
      --  deterministic for the bounds golden.
      Ping_Render.Render
        (F, "example.com", Fixture_Summary, Fixture_Hist,
         Fixture_Now, Window_Seconds => 10, Y_Min => 10.0,
         Y_Max => 50.0);
   end Draw_Ping_Bounds;

   procedure Draw_Ping_Interval (F : in out Tui.Terminal.Frame) is
   begin
      --  A 0.5 s interval gives ages 0 .. 9.5 over a 10 s window, so
      --  20 samples spread across the width while x labels stay 10 s.
      Ping_Render.Render
        (F, "example.com", Fixture_Summary, Fixture_Hist,
         Fixture_Now, Window_Seconds => 10,
         Interval_Seconds => 0.5);
   end Draw_Ping_Interval;

   function Snapshot_Path (Name : String) return String is
      --  Root `alr test` runs tests/run_all.sh, whose nested alr run may
      --  keep either the crate root or tests/ as the working directory.
      Root_Prefix : constant String :=
        (if Ada.Directories.Exists ("tests/run_all.sh")
           or else Ada.Directories.Exists ("tests/alire.toml")
         then "tests/"
         else "");
   begin
      return Root_Prefix & "snapshots/tui-ping/" & Name;
   end Snapshot_Path;

   function Sample (I : Natural) return Ping_Parse.Sample is
   begin
      if I = 12 or else I = 31 then
         return (Seq => I, Time_Ms => 0.0, Lost => True);
      end if;
      return
        (Seq     => I,
         Time_Ms => 20.0 + Float ((I * 7) mod 15),
         Lost    => False);
   end Sample;

   overriding procedure Register_Tests (T : in out Test_Case) is
      use AUnit.Test_Cases.Registration;
   begin
      Register_Routine
        (T, Test_Ping_Fixture'Access, "ping fixture snapshots");
      Register_Routine
        (T, Test_Ping_Fixture_Bounds'Access,
         "ping fixture bounds snapshot");
      Register_Routine
        (T, Test_Ping_Fixture_Interval'Access,
         "ping fixture half second interval snapshot");
      Register_Routine
        (T, Test_Narrow_Layout'Access, "narrow frame drops stats fields");
   end Register_Tests;

   overriding function Name (T : Test_Case) return AUnit.Message_String is
      pragma Unreferenced (T);
   begin
      return AUnit.Format ("Test_Snapshot");
   end Name;

   overriding function Location (T : Test_Case)
     return AUnit.Test_Info.Tested_Location
   is
      pragma Unreferenced (T);
   begin
      return (Tested_File => null, Tested_Line => -1,
              Tested_Column => -1, Tested_Name => null);
   end Location;

   procedure Test_Ping_Fixture
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Summary : Ping_Stats.Stats;
      Hist    : Ping_Stats.History;
      --  120x30 matches the gping reference capture so every stats field
      --  and the full axis frame fit on screen.
      Area    : constant Tui.Geometry.Rect :=
        (X => 0, Y => 0, Width => 120, Height => 30);
   begin
      for I in 1 .. 40 loop
         declare
            S : constant Ping_Parse.Sample := Sample (I);
         begin
            Ping_Stats.Add (Summary, S);
            Ping_Stats.Push (Hist, S);
         end;
      end loop;
      Assert (Ping_Stats.Length (Hist) = 40,
              "fixture keeps forty samples");
      Assert (Summary.Lost = 2, "fixture has two lost samples");

      Fixture_Summary := Summary;
      Fixture_Hist := Hist;

      declare
         B   : constant Tui.Buffer.Buffer :=
           Tui.Testing.Render (Area, Draw_Ping'Access);
         Txt : constant String := Tui.Testing.To_Text (B);
         Svg : constant String := Tui.Testing.To_SVG (B);
      begin
         Tui.Testing.Check_Snapshot
           (Snapshot_Path ("ping_fixture.txt"), Txt);
         Tui.Testing.Check_Snapshot
           (Snapshot_Path ("ping_fixture.svg"), Svg);
      end;
   end Test_Ping_Fixture;

   procedure Test_Ping_Fixture_Bounds
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Summary : Ping_Stats.Stats;
      Hist    : Ping_Stats.History;
      Area    : constant Tui.Geometry.Rect :=
        (X => 0, Y => 0, Width => 120, Height => 30);
   begin
      for I in 1 .. 40 loop
         declare
            S : constant Ping_Parse.Sample := Sample (I);
         begin
            Ping_Stats.Add (Summary, S);
            Ping_Stats.Push (Hist, S);
         end;
      end loop;
      Fixture_Summary := Summary;
      Fixture_Hist := Hist;

      declare
         B   : constant Tui.Buffer.Buffer :=
           Tui.Testing.Render (Area, Draw_Ping_Bounds'Access);
         Txt : constant String := Tui.Testing.To_Text (B);
         Svg : constant String := Tui.Testing.To_SVG (B);
      begin
         Tui.Testing.Check_Snapshot
           (Snapshot_Path ("ping_fixture_bounds.txt"), Txt);
         Tui.Testing.Check_Snapshot
           (Snapshot_Path ("ping_fixture_bounds.svg"), Svg);
         Assert (Ada.Strings.Fixed.Index (Txt, "50.000ms") > 0,
                 "bounds snapshot top y label is 50.000ms");
         Assert (Ada.Strings.Fixed.Index (Txt, "10.000ms") > 0,
                 "bounds snapshot bottom y label is 10.000ms");
         Assert (Ada.Strings.Fixed.Index (Txt, "11:59:50") > 0,
                 "bounds snapshot start label is 11:59:50");
         Assert (Ada.Strings.Fixed.Index (Txt, "11:59:55") > 0,
                 "bounds snapshot mid label is 11:59:55");
         Assert (Ada.Strings.Fixed.Index (Txt, "12:00:00") > 0,
                 "bounds snapshot end label is 12:00:00");
      end;
   end Test_Ping_Fixture_Bounds;

   procedure Test_Ping_Fixture_Interval
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Summary : Ping_Stats.Stats;
      Hist    : Ping_Stats.History;
      Area    : constant Tui.Geometry.Rect :=
        (X => 0, Y => 0, Width => 120, Height => 30);
   begin
      for I in 1 .. 40 loop
         declare
            S : constant Ping_Parse.Sample := Sample (I);
         begin
            Ping_Stats.Add (Summary, S);
            Ping_Stats.Push (Hist, S);
         end;
      end loop;
      Fixture_Summary := Summary;
      Fixture_Hist := Hist;

      declare
         B   : constant Tui.Buffer.Buffer :=
           Tui.Testing.Render (Area, Draw_Ping_Interval'Access);
         Txt : constant String := Tui.Testing.To_Text (B);
         Svg : constant String := Tui.Testing.To_SVG (B);
      begin
         Tui.Testing.Check_Snapshot
           (Snapshot_Path ("ping_fixture_interval.txt"), Txt);
         Tui.Testing.Check_Snapshot
           (Snapshot_Path ("ping_fixture_interval.svg"), Svg);
         Assert (Ada.Strings.Fixed.Index (Txt, "11:59:50") > 0,
                 "interval snapshot start label is 11:59:50");
         Assert (Ada.Strings.Fixed.Index (Txt, "11:59:55") > 0,
                 "interval snapshot mid label is 11:59:55");
         Assert (Ada.Strings.Fixed.Index (Txt, "12:00:00") > 0,
                 "interval snapshot end label is 12:00:00");
      end;
   end Test_Ping_Fixture_Interval;

   procedure Test_Narrow_Layout
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Area_95 : constant Tui.Geometry.Rect :=
        (X => 0, Y => 0, Width => 95, Height => 18);
      Area_80 : constant Tui.Geometry.Rect :=
        (X => 0, Y => 0, Width => 80, Height => 18);
      Area_39 : constant Tui.Geometry.Rect :=
        (X => 0, Y => 0, Width => 39, Height => 11);
      Txt_95  : constant String :=
        Tui.Testing.To_Text (Tui.Testing.Render (Area_95, Draw_Ping'Access));
      Txt_80  : constant String :=
        Tui.Testing.To_Text (Tui.Testing.Render (Area_80, Draw_Ping'Access));
      Txt_39  : constant String :=
        Tui.Testing.To_Text (Tui.Testing.Render (Area_39, Draw_Ping'Access));
   begin
      Assert (Ada.Strings.Fixed.Index (Txt_95, "jtr 7.486ms") > 0,
              "jtr fits after p95 drops at 95 columns");
      Assert (Ada.Strings.Fixed.Index (Txt_95, "t/o 2") > 0,
              "timeouts fit at 95 columns");
      Assert (Ada.Strings.Fixed.Index (Txt_95, "p95") = 0,
              "p95 dropped first at 95 columns");
      Assert (Ada.Strings.Fixed.Index (Txt_80, "example.com") = 1,
              "target starts at top-left");
      Assert (Ada.Strings.Fixed.Index (Txt_80, "avg 27.342ms") > 0,
              "avg fits at 80 columns");
      Assert (Ada.Strings.Fixed.Index (Txt_80, "t/o 2") > 0,
              "timeouts fit at 80 columns");
      Assert (Ada.Strings.Fixed.Index (Txt_80, "jtr") = 0,
              "jtr dropped after p95 at 80 columns");
      Assert (Ada.Strings.Fixed.Index (Txt_80, "p95") = 0,
              "p95 dropped first at 80 columns");
      Assert (Ada.Strings.Fixed.Index (Txt_80, "q to quit") = 0,
              "no footer line");
      Assert (Ada.Strings.Fixed.Index (Txt_39, "example.com") = 1,
              "too-small frame still shows target");
      Assert (Ada.Strings.Fixed.Index (Txt_39, "ms") = 0,
              "too-small frame has no graph or stats");
   end Test_Narrow_Layout;
end Test_Snapshot;
