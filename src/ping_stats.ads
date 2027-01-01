--  Ping_Stats: running latency statistics and a bounded rolling window of
--  recent samples. Pure logic, headless-testable.

with Ping_Parse;

package Ping_Stats is

   pragma SPARK_Mode (On);

   --  Number of samples kept in the rolling window.
   Max_Window : constant := 200;

   --  Finite latency bound assumed by the proof contracts.
   Max_Sample_Ms : constant := 2.0 ** 50;

   type Stats is record
      Sent    : Natural := 0;
      Lost    : Natural := 0;
      Min_Ms  : Float := 0.0;
      Avg_Ms  : Float := 0.0;
      Max_Ms  : Float := 0.0;
      Last_Ms : Float := 0.0;
   end record;

   --  Folds one parsed sample into the running totals. Lost samples only
   --  bump Sent and Lost; latency math uses received samples.
   procedure Add (S : in out Stats; X : Ping_Parse.Sample) with
     Pre => S.Sent < Natural'Last
       and then S.Lost <= S.Sent
       and then X.Time_Ms in -Max_Sample_Ms .. Max_Sample_Ms
       and then S.Min_Ms in -Max_Sample_Ms .. Max_Sample_Ms
       and then S.Max_Ms in -Max_Sample_Ms .. Max_Sample_Ms
       and then S.Avg_Ms in -Max_Sample_Ms .. Max_Sample_Ms,
     Post =>
       S.Sent = S'Old.Sent + 1
       and then (if X.Lost then S.Lost = S'Old.Lost + 1
                 else S.Lost = S'Old.Lost)
       and then S.Lost <= S.Sent;

   function Received (S : Stats) return Natural with
     Pre => S.Lost <= S.Sent;
   function Received (S : Stats) return Natural is (S.Sent - S.Lost);

   type Sample_Array is array (Positive range <>) of Ping_Parse.Sample;

   --  Ring buffer of the newest Max_Window samples. At (1) is the oldest
   --  sample still shown, At (Length) is the newest.
   type History is record
      Items : Sample_Array (1 .. Max_Window) :=
        [others => (Seq => 0, Time_Ms => 0.0, Lost => False)];
      Count : Natural := 0;
      Next  : Natural := 0;
   end record;

   procedure Push (H : in out History; X : Ping_Parse.Sample) with
     Pre => H.Count <= Max_Window and then H.Next <= Max_Window,
     Post => H.Count = Natural'Min (H'Old.Count + 1, Max_Window);

   function Length (H : History) return Natural is (H.Count);

   function Element
     (H : History; I : Positive) return Ping_Parse.Sample with
     Pre => I <= H.Count
       and then H.Count <= Max_Window
       and then H.Next <= Max_Window
       and then (for all J in 1 .. Max_Window =>
                    H.Items (J).Time_Ms in -Max_Sample_Ms .. Max_Sample_Ms),
     Post => Element'Result.Time_Ms in -Max_Sample_Ms .. Max_Sample_Ms;

   --  Largest received latency in the window, or 0.0 when none.
   function Window_Max (H : History) return Float with
     Pre => H.Count <= Max_Window
       and then H.Next <= Max_Window
       and then (for all I in 1 .. Max_Window =>
                    H.Items (I).Time_Ms in -Max_Sample_Ms .. Max_Sample_Ms);

   --  Mean absolute difference between consecutive received latencies in
   --  chronological order, or 0.0 with fewer than two received samples.
   function Jitter (H : History) return Float with
     Pre => H.Count <= Max_Window
       and then H.Next <= Max_Window
       and then (for all I in 1 .. Max_Window =>
                    H.Items (I).Time_Ms in -Max_Sample_Ms .. Max_Sample_Ms);

   --  Nearest-rank 95th percentile over received latencies in the window:
   --  rank = ceil (0.95 * N), clamped to 1 .. N, or 0.0 when none.
   function P95 (H : History) return Float with
     Pre => H.Count <= Max_Window
       and then H.Next <= Max_Window
       and then (for all I in 1 .. Max_Window =>
                    H.Items (I).Time_Ms in -Max_Sample_Ms .. Max_Sample_Ms);

end Ping_Stats;
