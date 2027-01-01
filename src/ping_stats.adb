package body Ping_Stats is

   pragma SPARK_Mode (On);

   procedure Add (S : in out Stats; X : Ping_Parse.Sample) is
      Received_Now : Natural;
   begin
      S.Sent := S.Sent + 1;
      if X.Lost then
         S.Lost := S.Lost + 1;
         return;
      end if;

      Received_Now := S.Sent - S.Lost;
      S.Last_Ms := X.Time_Ms;
      if Received_Now = 1 then
         S.Min_Ms := X.Time_Ms;
         S.Max_Ms := X.Time_Ms;
         S.Avg_Ms := X.Time_Ms;
      else
         if X.Time_Ms < S.Min_Ms then
            S.Min_Ms := X.Time_Ms;
         end if;
         if X.Time_Ms > S.Max_Ms then
            S.Max_Ms := X.Time_Ms;
         end if;
         --  Incremental mean: keeps the record free of a hidden sum field.
         S.Avg_Ms := S.Avg_Ms
           + (X.Time_Ms - S.Avg_Ms) / Float (Received_Now);
      end if;
   end Add;

   procedure Push (H : in out History; X : Ping_Parse.Sample) is
   begin
      H.Next := H.Next mod Max_Window + 1;
      H.Items (H.Next) := X;
      H.Count := Natural'Min (H.Count + 1, Max_Window);
   end Push;

   function Element
     (H : History; I : Positive) return Ping_Parse.Sample
   is
   begin
      if H.Count < Max_Window then
         return H.Items (I);
      end if;
      return H.Items ((H.Next + I - 1) mod Max_Window + 1);
   end Element;

   function Window_Max (H : History) return Float is
      Max : Float := 0.0;
   begin
      for I in 1 .. H.Count loop
         declare
            S : constant Ping_Parse.Sample := Element (H, I);
         begin
            if not S.Lost and then S.Time_Ms > Max then
               Max := S.Time_Ms;
            end if;
         end;
      end loop;
      return Max;
   end Window_Max;

   function Jitter (H : History) return Float is
      Prev      : Float := 0.0;
      Have_Prev : Boolean := False;
      Sum       : Float := 0.0;
      Pairs     : Natural := 0;
      Sum_Bound : constant := 1000.0 * Max_Sample_Ms;
   begin
      for I in 1 .. H.Count loop
         pragma Loop_Invariant (Pairs <= I - 1 and then Pairs <= H.Count);
         pragma Loop_Invariant
           (not Have_Prev
            or else Prev in -Max_Sample_Ms .. Max_Sample_Ms);
         pragma Loop_Invariant (Sum in 0.0 .. Sum_Bound);
         declare
            S : constant Ping_Parse.Sample := Element (H, I);
         begin
            if not S.Lost then
               if Have_Prev then
                  Sum := Sum + abs (S.Time_Ms - Prev);
                  --  Float proof bound: at most 199 pairs of 2 * Max_Sample_Ms
                  --  stay far below Sum_Bound, so this guard never fires.
                  if Sum > Sum_Bound then
                     Sum := Sum_Bound;
                  end if;
                  Pairs := Pairs + 1;
               end if;
               Prev := S.Time_Ms;
               Have_Prev := True;
            end if;
         end;
      end loop;
      if Pairs = 0 then
         return 0.0;
      end if;
      return Sum / Float (Pairs);
   end Jitter;

   function P95 (H : History) return Float is
      N : Natural := 0;
   begin
      for I in 1 .. H.Count loop
         pragma Loop_Invariant (N <= I - 1);
         if not Element (H, I).Lost then
            N := N + 1;
         end if;
      end loop;
      if N = 0 then
         return 0.0;
      end if;

      declare
         Values : array (1 .. Max_Window) of Float := [others => 0.0];
         --  ceil (0.95 * N) = ceil (19 * N / 20) for N in 1 .. Max_Window.
         Rank   : constant Positive :=
           Positive (Natural'Max
             (1,
              Natural'Min
                 (N, (19 * N + 19) / 20)));
         Tmp    : Float;
         J      : Natural := 0;
      begin
         for I in 1 .. H.Count loop
            pragma Loop_Invariant (J <= I - 1);
            declare
               S : constant Ping_Parse.Sample := Element (H, I);
            begin
               if not S.Lost then
                  J := J + 1;
                  Values (J) := S.Time_Ms;
               end if;
            end;
         end loop;

         --  Insertion sort is enough for the bounded Max_Window window.
         for I in 2 .. N loop
            Tmp := Values (I);
            J := I - 1;
            while J >= 1 and then Values (J) > Tmp loop
               pragma Loop_Invariant (J <= I - 1);
               pragma Loop_Invariant (J <= N);
               pragma Loop_Variant (Decreases => J);
               Values (J + 1) := Values (J);
               J := J - 1;
            end loop;
            Values (J + 1) := Tmp;
         end loop;

         return Values (Rank);
      end;
   end P95;

end Ping_Stats;
