with AUnit.Test_Cases;
with Test_Capture;
with Test_Cli;
with Test_Parse;
with Test_Snapshot;
with Test_Stats;

package body Test_Suite is
   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Ret : constant AUnit.Test_Suites.Access_Test_Suite :=
        new AUnit.Test_Suites.Test_Suite;
      Parse_Case   : constant AUnit.Test_Cases.Test_Case_Access :=
        new Test_Parse.Test_Case;
      Stats_Case   : constant AUnit.Test_Cases.Test_Case_Access :=
        new Test_Stats.Test_Case;
      Capture_Case : constant AUnit.Test_Cases.Test_Case_Access :=
        new Test_Capture.Test_Case;
      Snapshot_Case : constant AUnit.Test_Cases.Test_Case_Access :=
        new Test_Snapshot.Test_Case;
      Cli_Case      : constant AUnit.Test_Cases.Test_Case_Access :=
        new Test_Cli.Test_Case;
   begin
      Ret.Add_Test (Parse_Case);
      Ret.Add_Test (Stats_Case);
      Ret.Add_Test (Capture_Case);
      Ret.Add_Test (Snapshot_Case);
      Ret.Add_Test (Cli_Case);
      return Ret;
   end Suite;
end Test_Suite;
