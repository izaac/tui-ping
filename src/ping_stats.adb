package body Ping_Stats is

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

end Ping_Stats;
