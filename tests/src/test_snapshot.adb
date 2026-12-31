with Ada.Directories;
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

   procedure Draw_Ping (F : in out Tui.Terminal.Frame) is
   begin
      Ping_Render.Render
        (F, "example.com", Fixture_Summary, Fixture_Hist);
   end Draw_Ping;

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
      Area    : constant Tui.Geometry.Rect :=
        (X => 0, Y => 0, Width => 80, Height => 18);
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
end Test_Snapshot;
