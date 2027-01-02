--  Ping_CLI: pure command-line parser and help/version text for tui-ping.
--  No IO; it depends only on the standard library and the generated
--  configuration package, so it can be tested headless. Arguments are
--  processed strictly left to right: the first -h/--help, -v/-V/--version
--  wins over any other argument, and the first bad argument (unknown option,
--  empty target, extra positional) stops the scan with Bad_Args.

with Ada.Strings.Unbounded;
with Tui_Ping_Config;

package Ping_CLI is

   use type Ada.Strings.Unbounded.Unbounded_String;

   type Action is (Run, Show_Help, Show_Version, Bad_Args);

   --  Alias so the record component named Action does not hide the
   --  enumeration type of the same name.
   subtype Action_Kind is Action;

   type Parse_Result is record
      Action           : Action_Kind := Run;
      Target           : Ada.Strings.Unbounded.Unbounded_String;
      Message          : Ada.Strings.Unbounded.Unbounded_String;
      Window_Seconds   : Positive := 30;
      Y_Min            : Float := 0.0;
      Y_Max            : Float := 0.0;
      Interval_Seconds : Float := 0.2;
   end record;

   type String_List is
     array (Positive range <>) of Ada.Strings.Unbounded.Unbounded_String;

   --  Release version comes from the generated Alire config package.
   Version : constant String := Tui_Ping_Config.Crate_Version;

   --  Parses command-line arguments, excluding the program name. The
   --  result Target is empty for Run when no positional argument was
   --  given; the caller applies the default host.
   function Parse (Args : String_List) return Parse_Result with
     Post =>
       (if Parse'Result.Action = Run then
          Parse'Result.Message = ""
        elsif Parse'Result.Action = Bad_Args then
          Parse'Result.Message /= ""
          and then Parse'Result.Target = "");

   --  One-line version string: "tui-ping 0.2.3".
   function Version_Text return String with
     Post => Version_Text'Result = "tui-ping " & Version;

   --  Multi-line help text suitable for stdout and man-like output.
   function Help_Text return String with
     Post => Help_Text'Result /= "";

end Ping_CLI;
