with Ada.Strings.Unbounded;
with AUnit.Assertions;
with Ping_CLI;

package body Test_Cli is
   use AUnit.Assertions;
   use Ada.Strings.Unbounded;
   use Ping_CLI;

   function Arg (S : String) return Unbounded_String renames
     Ada.Strings.Unbounded.To_Unbounded_String;

   overriding procedure Register_Tests (T : in out Test_Case) is
      use AUnit.Test_Cases.Registration;
   begin
      Register_Routine
        (T, Test_Empty_Args_Default_Run'Access,
         "No arguments selects Run with empty target");
      Register_Routine
        (T, Test_Single_Target'Access, "Single positional target");
      Register_Routine
        (T, Test_Help_Variants'Access, "Help flag variants");
      Register_Routine
        (T, Test_Version_Variants'Access, "Version flag variants");
      Register_Routine
        (T, Test_Help_Version_Precedence'Access,
         "First help or version flag wins");
      Register_Routine
        (T, Test_Double_Dash'Access, "Double dash ends options");
      Register_Routine
        (T, Test_Unknown_Option'Access, "Unknown option is rejected");
      Register_Routine
        (T, Test_Extra_Positional'Access,
         "Extra positional argument is rejected");
      Register_Routine
        (T, Test_Empty_Target'Access, "Empty target is rejected");
      Register_Routine
        (T, Test_Version_And_Help_Text'Access,
         "Version constant and help text content");
   end Register_Tests;

   overriding function Name (T : Test_Case) return AUnit.Message_String is
      pragma Unreferenced (T);
   begin
      return AUnit.Format ("Test_Cli");
   end Name;

   overriding function Location (T : Test_Case)
     return AUnit.Test_Info.Tested_Location
   is
      pragma Unreferenced (T);
   begin
      return (Tested_File => null, Tested_Line => -1,
              Tested_Column => -1, Tested_Name => null);
   end Location;

   procedure Test_Empty_Args_Default_Run
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      R : constant Parse_Result :=
        Parse ([1 .. 0 => Arg ("")]);
   begin
      Assert (R.Action = Run, "no args selects Run");
      Assert (To_String (R.Target) = "", "target is empty for default");
      Assert (To_String (R.Message) = "", "no error message");
   end Test_Empty_Args_Default_Run;

   procedure Test_Single_Target
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      R : constant Parse_Result :=
        Parse ([1 => Arg ("example.com")]);
   begin
      Assert (R.Action = Run, "one positional selects Run");
      Assert (To_String (R.Target) = "example.com",
              "target is the positional argument");
   end Test_Single_Target;

   procedure Test_Help_Variants
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      H : constant Parse_Result := Parse ([1 => Arg ("-h")]);
      L : constant Parse_Result := Parse ([1 => Arg ("--help")]);
   begin
      Assert (H.Action = Show_Help, "-h selects Show_Help");
      Assert (L.Action = Show_Help, "--help selects Show_Help");
   end Test_Help_Variants;

   procedure Test_Version_Variants
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Lower : constant Parse_Result := Parse ([1 => Arg ("-v")]);
      Upper : constant Parse_Result := Parse ([1 => Arg ("-V")]);
      Long  : constant Parse_Result := Parse ([1 => Arg ("--version")]);
   begin
      Assert (Lower.Action = Show_Version, "-v selects Show_Version");
      Assert (Upper.Action = Show_Version, "-V selects Show_Version");
      Assert (Long.Action = Show_Version, "--version selects Show_Version");
   end Test_Version_Variants;

   procedure Test_Help_Version_Precedence
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      A : constant Parse_Result :=
        Parse ([1 => Arg ("example.com"), 2 => Arg ("--help")]);
      B : constant Parse_Result :=
        Parse ([1 => Arg ("--help"), 2 => Arg ("--nope")]);
      C : constant Parse_Result :=
        Parse ([1 => Arg ("example.com"), 2 => Arg ("-V")]);
      D : constant Parse_Result :=
        Parse ([1 => Arg ("-V"), 2 => Arg ("--bad")]);
      E : constant Parse_Result :=
        Parse ([1 => Arg ("--nope"), 2 => Arg ("--help")]);
   begin
      Assert (A.Action = Show_Help, "help wins after positional");
      Assert (B.Action = Show_Help, "help wins before unknown option");
      Assert (C.Action = Show_Version, "version wins after positional");
      Assert (D.Action = Show_Version, "version wins before unknown option");
      Assert (E.Action = Bad_Args,
              "earlier unknown option stops the scan");
   end Test_Help_Version_Precedence;

   procedure Test_Double_Dash
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      A : constant Parse_Result :=
        Parse ([1 => Arg ("--"), 2 => Arg ("--help")]);
      B : constant Parse_Result :=
        Parse ([1 => Arg ("--"), 2 => Arg ("-V")]);
      C : constant Parse_Result :=
        Parse ([1 => Arg ("--"), 2 => Arg ("a"), 3 => Arg ("b")]);
   begin
      Assert (A.Action = Run and then To_String (A.Target) = "--help",
              "-- treats --help as the target");
      Assert (B.Action = Run and then To_String (B.Target) = "-V",
              "-- treats -V as the target");
      Assert (C.Action = Bad_Args,
              "-- does not allow two positional arguments");
   end Test_Double_Dash;

   procedure Test_Unknown_Option
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      A : constant Parse_Result := Parse ([1 => Arg ("-x")]);
      B : constant Parse_Result := Parse ([1 => Arg ("--nope")]);
   begin
      Assert (A.Action = Bad_Args, "unknown short option rejected");
      Assert (To_String (A.Message) = "unknown option: -x",
              "short option message names the flag");
      Assert (B.Action = Bad_Args, "unknown long option rejected");
      Assert (To_String (B.Message) = "unknown option: --nope",
              "long option message names the flag");
   end Test_Unknown_Option;

   procedure Test_Extra_Positional
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      R : constant Parse_Result :=
        Parse ([1 => Arg ("1.1.1.1"), 2 => Arg ("9.9.9.9")]);
   begin
      Assert (R.Action = Bad_Args, "two positionals rejected");
      Assert (To_String (R.Message) = "unexpected argument: 9.9.9.9",
              "message names the extra argument");
      Assert (To_String (R.Target) = "", "rejected parse keeps no target");
   end Test_Extra_Positional;

   procedure Test_Empty_Target
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      R : constant Parse_Result := Parse ([1 => Arg ("")]);
   begin
      Assert (R.Action = Bad_Args, "empty positional rejected");
      Assert (To_String (R.Message) = "empty target",
              "empty target message");
   end Test_Empty_Target;

   procedure Test_Version_And_Help_Text
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Help : constant String := Help_Text;

      function Same (A, B : String) return Boolean is
      begin
         return A = B;
      end Same;

      function Contains (Haystack, Needle : String) return Boolean is
      begin
         if Needle'Length = 0 or else Haystack'Length < Needle'Length then
            return False;
         end if;
         for I in Haystack'First
           .. Haystack'Last - Needle'Length + 1
         loop
            if Haystack (I .. I + Needle'Length - 1) = Needle then
               return True;
            end if;
         end loop;
         return False;
      end Contains;
   begin
      Assert (Same (Version, "0.1.1"), "version matches alire.toml");
      Assert (Version_Text = "tui-ping 0.1.1", "version banner");
      Assert (Contains (Help, "Usage: tui-ping [OPTIONS] [HOST]"),
              "help shows usage line");
      Assert (Contains (Help, "-h, --help"), "help lists --help");
      Assert (Contains (Help, "-v, -V, --version"),
              "help lists version flags");
      Assert (Contains (Help, "1.1.1.1"), "help lists default host");
      Assert (Contains (Help, "q"), "help lists q key");
      Assert (Contains (Help, "Ctrl-C"), "help lists Ctrl-C key");
      Assert (Contains (Help, "Exit status"), "help lists exit status");
   end Test_Version_And_Help_Text;
end Test_Cli;
