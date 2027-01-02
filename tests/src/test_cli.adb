with Ada.Strings.Unbounded;
with AUnit.Assertions;
with Ping_CLI;
with Tui_Ping_Config;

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
        (T, Test_Buffer_Options'Access, "Buffer option forms");
      Register_Routine
        (T, Test_Buffer_Rejects'Access, "Invalid buffer values rejected");
      Register_Routine
        (T, Test_Y_Bounds_Options'Access, "Y bound option forms");
      Register_Routine
        (T, Test_Y_Bounds_Rejects'Access, "Invalid Y bounds rejected");
      Register_Routine
        (T, Test_Zero_Min'Access, "-0 sets explicit zero minimum");
      Register_Routine
        (T, Test_Watch_Interval_Options'Access,
         "Watch interval option forms");
      Register_Routine
        (T, Test_Watch_Interval_Rejects'Access,
         "Invalid watch intervals rejected");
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
      Assert (R.Window_Seconds = 30, "default window is 30 seconds");
      Assert (R.Y_Min = 0.0, "default y minimum is zero");
      Assert (R.Y_Max = 0.0, "default y maximum is auto");
      Assert (R.Interval_Seconds = 0.2,
              "default watch interval is 0.2 seconds");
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

   procedure Test_Buffer_Options
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      A : constant Parse_Result :=
        Parse ([1 => Arg ("-b"), 2 => Arg ("15")]);
      B : constant Parse_Result := Parse ([1 => Arg ("-b15")]);
      C : constant Parse_Result :=
        Parse ([1 => Arg ("--buffer"), 2 => Arg ("10")]);
      D : constant Parse_Result := Parse ([1 => Arg ("--buffer=10")]);
      E : constant Parse_Result :=
        Parse ([1 => Arg ("-b"), 2 => Arg ("60"),
                3 => Arg ("example.com")]);
   begin
      Assert (A.Action = Run and then A.Window_Seconds = 15,
              "-b 15 sets a 15 second window");
      Assert (B.Action = Run and then B.Window_Seconds = 15,
              "-b15 attaches the value");
      Assert (C.Action = Run and then C.Window_Seconds = 10,
              "--buffer 10 sets a 10 second window");
      Assert (D.Action = Run and then D.Window_Seconds = 10,
              "--buffer=10 accepts the equals form");
      Assert (E.Action = Run and then E.Window_Seconds = 60
                and then To_String (E.Target) = "example.com",
              "buffer option combines with a target");
   end Test_Buffer_Options;

   procedure Test_Buffer_Rejects
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Zero     : constant Parse_Result :=
        Parse ([1 => Arg ("-b"), 2 => Arg ("0")]);
      Garbage  : constant Parse_Result :=
        Parse ([1 => Arg ("-b"), 2 => Arg ("abc")]);
      Long_Zero : constant Parse_Result :=
        Parse ([1 => Arg ("--buffer=0")]);
      Missing  : constant Parse_Result := Parse ([1 => Arg ("-b")]);
      Overflow : constant Parse_Result :=
        Parse ([1 => Arg ("-b"), 2 => Arg ("99999999999999999999")]);
      Negative : constant Parse_Result :=
        Parse ([1 => Arg ("--buffer"), 2 => Arg ("-5")]);
   begin
      Assert (Zero.Action = Bad_Args, "-b 0 rejected");
      Assert (To_String (Zero.Message) = "invalid buffer value: 0",
              "zero buffer message names the value");
      Assert (Garbage.Action = Bad_Args, "-b abc rejected");
      Assert (Long_Zero.Action = Bad_Args, "--buffer=0 rejected");
      Assert (Missing.Action = Bad_Args, "-b without a value rejected");
      Assert (To_String (Missing.Message)
                = "option requires an argument: -b",
              "missing buffer message names the option");
      Assert (Overflow.Action = Bad_Args, "overflowing buffer rejected");
      Assert (Negative.Action = Bad_Args, "negative buffer rejected");
   end Test_Buffer_Rejects;

   procedure Test_Y_Bounds_Options
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Both : constant Parse_Result :=
        Parse ([1 => Arg ("--ymin"), 2 => Arg ("10"),
                3 => Arg ("--ymax"), 4 => Arg ("50")]);
      Min  : constant Parse_Result :=
        Parse ([1 => Arg ("--ymin=5")]);
      Max  : constant Parse_Result :=
        Parse ([1 => Arg ("--ymax"), 2 => Arg ("25.5")]);
      Dec  : constant Parse_Result :=
        Parse ([1 => Arg ("--ymin"), 2 => Arg ("2.5"),
                3 => Arg ("--ymax=7.25")]);
   begin
      Assert (Both.Action = Run and then Both.Y_Min = 10.0
                and then Both.Y_Max = 50.0,
              "--ymin 10 --ymax 50 sets both bounds");
      Assert (Min.Action = Run and then Min.Y_Min = 5.0
                and then Min.Y_Max = 0.0,
              "--ymin=5 sets the minimum and keeps auto maximum");
      Assert (Max.Action = Run and then Max.Y_Min = 0.0
                and then Max.Y_Max = 25.5,
              "--ymax sets the maximum and keeps zero minimum");
      Assert (Dec.Action = Run and then Dec.Y_Min = 2.5
                and then Dec.Y_Max = 7.25,
              "decimal bounds parse");
   end Test_Y_Bounds_Options;

   procedure Test_Y_Bounds_Rejects
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Zero_Max : constant Parse_Result :=
        Parse ([1 => Arg ("--ymax"), 2 => Arg ("0")]);
      Inverted : constant Parse_Result :=
        Parse ([1 => Arg ("--ymin"), 2 => Arg ("30"),
                3 => Arg ("--ymax"), 4 => Arg ("10")]);
      Equal    : constant Parse_Result :=
        Parse ([1 => Arg ("--ymin"), 2 => Arg ("20"),
                3 => Arg ("--ymax"), 4 => Arg ("20")]);
      Garbage  : constant Parse_Result :=
        Parse ([1 => Arg ("--ymin"), 2 => Arg ("abc")]);
      Two_Dots : constant Parse_Result :=
        Parse ([1 => Arg ("--ymax=1.2.3")]);
      Nan      : constant Parse_Result :=
        Parse ([1 => Arg ("--ymin=nan")]);
      Inf      : constant Parse_Result :=
        Parse ([1 => Arg ("--ymax=inf")]);
      Negative : constant Parse_Result :=
        Parse ([1 => Arg ("--ymin"), 2 => Arg ("-5")]);
      Missing  : constant Parse_Result := Parse ([1 => Arg ("--ymax")]);
   begin
      Assert (Zero_Max.Action = Bad_Args, "--ymax 0 rejected");
      Assert (To_String (Zero_Max.Message)
                = "--ymax must be greater than 0",
              "zero maximum message");
      Assert (Inverted.Action = Bad_Args, "inverted bounds rejected");
      Assert (To_String (Inverted.Message)
                = "--ymin must be less than --ymax",
              "inverted bounds message");
      Assert (Equal.Action = Bad_Args, "equal bounds rejected");
      Assert (Garbage.Action = Bad_Args, "garbage ymin rejected");
      Assert (To_String (Garbage.Message) = "invalid --ymin value: abc",
              "invalid ymin message names the value");
      Assert (Two_Dots.Action = Bad_Args, "two decimal points rejected");
      Assert (Nan.Action = Bad_Args, "NaN rejected");
      Assert (Inf.Action = Bad_Args, "inf rejected");
      Assert (Negative.Action = Bad_Args, "negative ymin rejected");
      Assert (Missing.Action = Bad_Args, "missing ymax value rejected");
      Assert (To_String (Missing.Message)
                = "option requires an argument: --ymax",
              "missing ymax message names the option");
   end Test_Y_Bounds_Rejects;

   procedure Test_Zero_Min
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Alone : constant Parse_Result := Parse ([1 => Arg ("-0")]);
      Bound : constant Parse_Result :=
        Parse ([1 => Arg ("-0"), 2 => Arg ("--ymax"), 3 => Arg ("20")]);
      Reset : constant Parse_Result :=
        Parse ([1 => Arg ("--ymin"), 2 => Arg ("40"),
                3 => Arg ("-0"),
                4 => Arg ("--ymax"), 5 => Arg ("20")]);
   begin
      Assert (Alone.Action = Run and then Alone.Y_Min = 0.0
                and then Alone.Y_Max = 0.0,
              "-0 alone is accepted with zero minimum");
      Assert (Bound.Action = Run and then Bound.Y_Min = 0.0
                and then Bound.Y_Max = 20.0,
              "-0 combines with --ymax");
      Assert (Reset.Action = Run and then Reset.Y_Min = 0.0,
              "-0 resets an earlier --ymin");
   end Test_Zero_Min;

   procedure Test_Watch_Interval_Options
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      A : constant Parse_Result :=
        Parse ([1 => Arg ("-n"), 2 => Arg ("0.5")]);
      B : constant Parse_Result := Parse ([1 => Arg ("-n0.5")]);
      C : constant Parse_Result := Parse ([1 => Arg ("--watch-interval=1")]);
      D : constant Parse_Result :=
        Parse ([1 => Arg ("--watch-interval"), 2 => Arg ("2")]);
      E : constant Parse_Result :=
        Parse ([1 => Arg ("-n"), 2 => Arg ("0.25"),
                3 => Arg ("example.com")]);
   begin
      Assert (A.Action = Run and then A.Interval_Seconds = 0.5,
              "-n 0.5 sets a half second interval");
      Assert (B.Action = Run and then B.Interval_Seconds = 0.5,
              "-n0.5 attaches the value");
      Assert (C.Action = Run and then C.Interval_Seconds = 1.0,
              "--watch-interval=1 accepts the equals form");
      Assert (D.Action = Run and then D.Interval_Seconds = 2.0,
              "--watch-interval 2 sets a two second interval");
      Assert (E.Action = Run and then E.Interval_Seconds = 0.25
                and then To_String (E.Target) = "example.com",
              "watch interval combines with a target");
   end Test_Watch_Interval_Options;

   procedure Test_Watch_Interval_Rejects
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      Zero      : constant Parse_Result :=
        Parse ([1 => Arg ("-n"), 2 => Arg ("0")]);
      Negative  : constant Parse_Result :=
        Parse ([1 => Arg ("-n"), 2 => Arg ("-1")]);
      Garbage   : constant Parse_Result :=
        Parse ([1 => Arg ("-n"), 2 => Arg ("abc")]);
      Too_Large : constant Parse_Result :=
        Parse ([1 => Arg ("-n"), 2 => Arg ("100")]);
      Two_Dots  : constant Parse_Result :=
        Parse ([1 => Arg ("-n"), 2 => Arg ("1.2.3")]);
      Missing   : constant Parse_Result := Parse ([1 => Arg ("-n")]);
      Empty     : constant Parse_Result :=
        Parse ([1 => Arg ("--watch-interval=")]);
      Nan       : constant Parse_Result :=
        Parse ([1 => Arg ("-n"), 2 => Arg ("nan")]);
   begin
      Assert (Zero.Action = Bad_Args, "-n 0 rejected");
      Assert (To_String (Zero.Message) = "invalid watch interval: 0",
              "zero interval message names the value");
      Assert (Negative.Action = Bad_Args, "-n -1 rejected");
      Assert (Garbage.Action = Bad_Args, "-n abc rejected");
      Assert (Too_Large.Action = Bad_Args, "-n 100 rejected");
      Assert (Two_Dots.Action = Bad_Args, "multi-dot interval rejected");
      Assert (Missing.Action = Bad_Args, "-n without a value rejected");
      Assert (To_String (Missing.Message)
                = "option requires an argument: -n",
              "missing interval message names the option");
      Assert (Empty.Action = Bad_Args, "empty --watch-interval= rejected");
      Assert (Nan.Action = Bad_Args, "NaN interval rejected");
   end Test_Watch_Interval_Rejects;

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
      Assert (Same (Version, Tui_Ping_Config.Crate_Version),
              "version matches alire.toml");
      Assert (Version_Text = "tui-ping " & Version, "version banner");
      Assert (Contains (Help, "Usage: tui-ping [OPTIONS] [HOST]"),
              "help shows usage line");
      Assert (Contains (Help, "-h, --help"), "help lists --help");
      Assert (Contains (Help, "-v, -V, --version"),
              "help lists version flags");
      Assert (Contains (Help, "-b"), "help lists -b");
      Assert (Contains (Help, "-n"), "help lists -n");
      Assert (Contains (Help, "--watch-interval"),
              "help lists --watch-interval");
      Assert (Contains (Help, "--ymin"), "help lists --ymin");
      Assert (Contains (Help, "--ymax"), "help lists --ymax");
      Assert (Contains (Help, "1.1.1.1"), "help lists default host");
      Assert (Contains (Help, "q"), "help lists q key");
      Assert (Contains (Help, "Ctrl-C"), "help lists Ctrl-C key");
      Assert (Contains (Help, "Exit status"), "help lists exit status");
   end Test_Version_And_Help_Text;
end Test_Cli;
