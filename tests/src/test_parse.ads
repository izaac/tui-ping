with AUnit.Test_Cases;
with AUnit.Test_Info;

package Test_Parse is
   type Test_Case is new AUnit.Test_Cases.Test_Case with null record;

   overriding procedure Register_Tests (T : in out Test_Case);
   overriding function Name (T : Test_Case) return AUnit.Message_String;
   overriding function Location (T : Test_Case)
     return AUnit.Test_Info.Tested_Location;

   procedure Test_Mac_Reply
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Linux_Reply
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Mac_Timeout
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Linux_Timeout
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Garbage
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Time_Integer
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Time_Leading_Dot
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Reject_Bad_Time
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Reject_Bad_Seq
     (T : in out AUnit.Test_Cases.Test_Case'Class);
end Test_Parse;
