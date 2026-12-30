with AUnit.Assertions;
with GNAT.Expect;
with Ping_Capture;

package body Test_Capture is
   use AUnit.Assertions;

   overriding procedure Register_Tests (T : in out Test_Case) is
      use AUnit.Test_Cases.Registration;
   begin
      Register_Routine
        (T, Test_Overlong_Line_No_Residual'Access,
         "Over-long line leaves no residual");
      Register_Routine
        (T, Test_Normal_Lines'Access, "Split complete lines");
   end Register_Tests;

   overriding function Name (T : Test_Case) return AUnit.Message_String is
      pragma Unreferenced (T);
   begin
      return AUnit.Format ("Test_Capture");
   end Name;

   overriding function Location (T : Test_Case)
     return AUnit.Test_Info.Tested_Location
   is
      pragma Unreferenced (T);
   begin
      return (Tested_File => null, Tested_Line => -1,
              Tested_Column => -1, Tested_Name => null);
   end Location;

   procedure Test_Overlong_Line_No_Residual
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      D      : GNAT.Expect.Process_Descriptor;
      Line   : String (1 .. 4);
      Last   : Natural;
      Popped : Boolean;
   begin
      Ping_Capture.Output_Filter
        (D, "0123456789" & ASCII.LF & "NEXT" & ASCII.LF);

      Popped := Ping_Capture.Pop_Line (Line, Last);
      Assert (Popped, "truncated line must be returned");
      Assert (Last = 4, "line truncates to caller buffer length");
      Assert (Line (1 .. 4) = "0123", "first four characters kept");

      Popped := Ping_Capture.Pop_Line (Line, Last);
      Assert (Popped, "following line must be returned");
      Assert (Last = 4, "following line has length four");
      Assert (Line (1 .. 4) = "NEXT",
              "no residual from the over-long line");

      Assert (not Ping_Capture.Pop_Line (Line, Last),
              "buffer is empty after complete lines");
   end Test_Overlong_Line_No_Residual;

   procedure Test_Normal_Lines
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      D      : GNAT.Expect.Process_Descriptor;
      Line   : String (1 .. 32);
      Last   : Natural;
      Popped : Boolean;
   begin
      Ping_Capture.Output_Filter (D, "ab" & ASCII.CR & ASCII.LF);
      Popped := Ping_Capture.Pop_Line (Line, Last);
      Assert (Popped, "complete line must be returned");
      Assert (Last = 2 and then Line (1 .. 2) = "ab",
              "CR and LF are stripped");

      Ping_Capture.Output_Filter (D, "partial");
      Assert (not Ping_Capture.Pop_Line (Line, Last),
              "partial line waits for LF");
      Ping_Capture.Output_Filter (D, " rest" & ASCII.LF);
      Popped := Ping_Capture.Pop_Line (Line, Last);
      Assert (Popped, "line completes after later bytes");
      Assert (Line (1 .. Last) = "partial rest",
              "pieces reassemble into one line");
   end Test_Normal_Lines;
end Test_Capture;
