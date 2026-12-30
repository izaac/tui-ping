with AUnit.Assertions;
with Ping_Parse;
with Ping_Stats;

package body Test_Stats is
   use AUnit.Assertions;
   use Ping_Stats;

   function Recv (Seq : Natural; Ms : Float) return Ping_Parse.Sample is
     ((Seq => Seq, Time_Ms => Ms, Lost => False));

   function Lost (Seq : Natural) return Ping_Parse.Sample is
     ((Seq => Seq, Time_Ms => 0.0, Lost => True));

   overriding procedure Register_Tests (T : in out Test_Case) is
      use AUnit.Test_Cases.Registration;
   begin
      Register_Routine
        (T, Test_Stats_Math'Access, "Running latency statistics");
      Register_Routine
        (T, Test_Stats_First_Lost'Access, "Lost samples do not skew stats");
      Register_Routine
        (T, Test_History_Rolling'Access, "Rolling window keeps newest");
   end Register_Tests;

   overriding function Name (T : Test_Case) return AUnit.Message_String is
      pragma Unreferenced (T);
   begin
      return AUnit.Format ("Test_Stats");
   end Name;

   overriding function Location (T : Test_Case)
     return AUnit.Test_Info.Tested_Location
   is
      pragma Unreferenced (T);
   begin
      return (Tested_File => null, Tested_Line => -1,
              Tested_Column => -1, Tested_Name => null);
   end Location;

   procedure Test_Stats_Math
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      S : Stats;
   begin
      Add (S, Recv (1, 10.0));
      Add (S, Recv (2, 20.0));
      Add (S, Lost (3));
      Add (S, Recv (4, 15.0));

      Assert (S.Sent = 4, "four samples sent");
      Assert (S.Lost = 1, "one sample lost");
      Assert (Received (S) = 3, "three replies received");
      Assert (abs (S.Min_Ms - 10.0) < 0.001, "min must be 10.0");
      Assert (abs (S.Max_Ms - 20.0) < 0.001, "max must be 20.0");
      Assert (abs (S.Avg_Ms - 15.0) < 0.001, "avg must be 15.0");
      Assert (abs (S.Last_Ms - 15.0) < 0.001, "last must be 15.0");
   end Test_Stats_Math;

   procedure Test_Stats_First_Lost
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      S : Stats;
   begin
      Add (S, Lost (1));
      Assert (S.Sent = 1, "sent counts the lost sample");
      Assert (S.Lost = 1, "lost counts the lost sample");
      Assert (S.Min_Ms = 0.0 and then S.Max_Ms = 0.0
              and then S.Avg_Ms = 0.0 and then S.Last_Ms = 0.0,
              "no received samples leaves latency fields zero");
   end Test_Stats_First_Lost;

   procedure Test_History_Rolling
     (T : in out AUnit.Test_Cases.Test_Case'Class)
   is
      pragma Unreferenced (T);
      H : History;
   begin
      Push (H, Recv (1, 1.0));
      Push (H, Recv (2, 2.0));
      Push (H, Recv (3, 3.0));
      Assert (Length (H) = 3, "window holds three samples");
      Assert (Element (H, 1).Seq = 1, "oldest sample first");
      Assert (Element (H, 3).Seq = 3, "newest sample last");
      Assert (abs (Window_Max (H) - 3.0) < 0.001,
              "window max is 3.0");

      for I in 4 .. Max_Window + 5 loop
         Push (H, Recv (I, Float (I)));
      end loop;
      Assert (Length (H) = Max_Window, "window stays bounded");
      Assert (Element (H, 1).Seq = 6, "oldest surviving sample is 6");
      Assert (Element (H, Max_Window).Seq = Max_Window + 5,
              "newest sample is the last pushed");
      Assert (abs (Window_Max (H) - Float (Max_Window + 5)) < 0.001,
              "max comes from the retained window");

      Push (H, Lost (Max_Window + 6));
      Assert (Length (H) = Max_Window,
              "lost sample still keeps window bounded");
      Assert (Element (H, Max_Window).Lost,
              "lost sample is stored in the window");
   end Test_History_Rolling;
end Test_Stats;
