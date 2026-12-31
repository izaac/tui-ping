with AUnit.Test_Cases;
with AUnit.Test_Info;

package Test_Stats is
   type Test_Case is new AUnit.Test_Cases.Test_Case with null record;

   overriding procedure Register_Tests (T : in out Test_Case);
   overriding function Name (T : Test_Case) return AUnit.Message_String;
   overriding function Location (T : Test_Case)
     return AUnit.Test_Info.Tested_Location;

   procedure Test_Stats_Math
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Stats_First_Lost
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_History_Rolling
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Jitter
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_P95
     (T : in out AUnit.Test_Cases.Test_Case'Class);
end Test_Stats;
