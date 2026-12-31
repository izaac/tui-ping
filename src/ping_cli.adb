with Ada.Characters.Latin_1;

package body Ping_CLI is

   package Latin_1 renames Ada.Characters.Latin_1;

   use Ada.Strings.Unbounded;

   function Parse (Args : String_List) return Parse_Result is
      Result    : Parse_Result;
      End_Opts  : Boolean := False;
      Has_Host  : Boolean := False;
      Host      : Unbounded_String := Null_Unbounded_String;

      function Bad (Msg : String) return Parse_Result is
        ((Action  => Bad_Args,
          Target  => Null_Unbounded_String,
          Message => To_Unbounded_String (Msg)));
   begin
      for I in Args'Range loop
         declare
            Arg : constant String := To_String (Args (I));
         begin
            if not End_Opts and then Arg = "--" then
               End_Opts := True;
            elsif not End_Opts and then (Arg = "-h" or else Arg = "--help")
            then
               return
                 (Action  => Show_Help,
                  Target  => Null_Unbounded_String,
                  Message => Null_Unbounded_String);
            elsif not End_Opts
              and then (Arg = "-v"
                        or else Arg = "-V"
                        or else Arg = "--version")
            then
               return
                 (Action  => Show_Version,
                  Target  => Null_Unbounded_String,
                  Message => Null_Unbounded_String);
            elsif not End_Opts
              and then Arg'Length > 0
              and then Arg (Arg'First) = '-'
            then
               return Bad ("unknown option: " & Arg);
            elsif Arg = "" then
               return Bad ("empty target");
            elsif Has_Host then
               return Bad ("unexpected argument: " & Arg);
            else
               Host := Args (I);
               Has_Host := True;
            end if;
         end;
      end loop;
      Result.Action := Run;
      Result.Target := Host;
      return Result;
   end Parse;

   function Version_Text return String is
   begin
      return "tui-ping " & Version;
   end Version_Text;

   function Help_Text return String is
   begin
      return
        "Usage: tui-ping [OPTIONS] [HOST]" & Latin_1.LF &
        Latin_1.LF &
        "Live ping monitor: pings HOST and draws a braille latency" &
        " graph with running statistics." & Latin_1.LF &
        Latin_1.LF &
        "Arguments:" & Latin_1.LF &
        "  HOST                Host or address to ping (default:" &
        " 1.1.1.1)" & Latin_1.LF &
        Latin_1.LF &
        "Options:" & Latin_1.LF &
        "  -h, --help          Show this help and exit" & Latin_1.LF &
        "  -v, -V, --version   Show version and exit" & Latin_1.LF &
        "  --                  End of options; next argument is HOST" &
        Latin_1.LF &
        Latin_1.LF &
        "Keys:" & Latin_1.LF &
        "  q                   Quit" & Latin_1.LF &
        "  Ctrl-C              Quit" & Latin_1.LF &
        Latin_1.LF &
        "Arguments are processed left to right; the first help or" &
        " version option wins." & Latin_1.LF &
        Latin_1.LF &
        "Examples:" & Latin_1.LF &
        "  tui-ping" & Latin_1.LF &
        "  tui-ping example.com" & Latin_1.LF &
        "  tui-ping -- 192.0.2.10" & Latin_1.LF &
        Latin_1.LF &
        "Exit status:" & Latin_1.LF &
        "  0  Success" & Latin_1.LF &
        "  1  Runtime failure (ping missing or failed to start)" &
        Latin_1.LF &
        "  2  Invalid command line arguments";
   end Help_Text;

end Ping_CLI;
