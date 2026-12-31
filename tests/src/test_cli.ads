with AUnit.Test_Cases;
with AUnit.Test_Info;

package Test_Cli is
   type Test_Case is new AUnit.Test_Cases.Test_Case with null record;

   overriding procedure Register_Tests (T : in out Test_Case);
   overriding function Name (T : Test_Case) return AUnit.Message_String;
   overriding function Location (T : Test_Case)
     return AUnit.Test_Info.Tested_Location;

   procedure Test_Empty_Args_Default_Run
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Single_Target
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Help_Variants
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Version_Variants
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Help_Version_Precedence
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Double_Dash
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Unknown_Option
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Extra_Positional
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Empty_Target
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Buffer_Options
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Buffer_Rejects
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Y_Bounds_Options
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Y_Bounds_Rejects
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Zero_Min
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Watch_Interval_Options
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Watch_Interval_Rejects
     (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Version_And_Help_Text
     (T : in out AUnit.Test_Cases.Test_Case'Class);
end Test_Cli;
