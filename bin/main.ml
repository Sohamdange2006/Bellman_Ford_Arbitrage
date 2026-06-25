(* FX triangular-arbitrage detector.

   Idea: make every currency a graph node. An exchange rate r from currency
   u to v becomes a directed edge  u -> v  with weight  -log(r).
   Walk a cycle and the rates multiply: r1 * r2 * ... * rk.
   That product > 1 is an arbitrage (you end up with more than you started).
   Take -log of everything and the SAME condition becomes
       (-log r1) + (-log r2) + ... + (-log rk) < 0,
   i.e. a negative-weight cycle. Bellman-Ford is the textbook way to find one. *)

(* types *)

type edge = {
  src    : int;     (* source currency index      *)
  dst    : int;     (* destination currency index *)
  rate   : float;   (* exchange rate src -> dst    *)
  weight : float;   (* -log(rate)                  *)
}

type graph = {
  n     : int;            (* number of currencies        *)
  names : string array;   (* index -> currency name      *)
  edges : edge array;     (* every directed rate as edge *)
}

(*  load "FROM,TO,RATE" lines into a graph *)

let load_graph (path : string) : graph =
  let ic = open_in path in
  let ids   = Hashtbl.create 16 in   (* currency name -> index *)
  let names = ref [] in              (* names, newest first    *)
  let next  = ref 0 in

  (* hand back the index for a currency, assigning a fresh one on first sight *)
  let id_of name =
    match Hashtbl.find_opt ids name with
    | Some i -> i
    | None ->
        let i = !next in
        Hashtbl.add ids name i;
        names := name :: !names;
        incr next;
        i
  in

  let edges = ref [] in
  (try
     while true do
       let line = String.trim (input_line ic) in
       (* skip blank lines and comments starting with '#' *)
       if String.length line > 0 && line.[0] <> '#' then
         match String.split_on_char ',' line with
         | [a; b; r] ->
             let u = id_of (String.trim a) in
             let v = id_of (String.trim b) in
             let rate = float_of_string (String.trim r) in
             edges := { src = u; dst = v; rate; weight = -. log rate } :: !edges
         | _ -> ()   (* ignore malformed rows *)
     done
   with End_of_file -> close_in ic);

  let n = !next in
  (* !names is newest-first; index 0 is the oldest, so it sits at the tail *)
  let names_arr = Array.make n "" in
  List.iteri (fun i name -> names_arr.(n - 1 - i) <- name) !names;
  { n; names = names_arr; edges = Array.of_list !edges }

(*  Bellman-Ford with negative-cycle recovery  *)

(* Returns the cycle as a list of currency indices in trade order, or None. *)
let find_negative_cycle (g : graph) : int list option =
  (* Start every distance at 0.0 instead of +inf. That is exactly like adding
     a virtual source with a 0-weight edge to every node, so a negative cycle
     ANYWHERE in the graph gets detected, not only one reachable from a single
     chosen start currency. *)
  let dist = Array.make g.n 0.0 in
  let pred = Array.make g.n (-1) in

  (* relax all edges n-1 times *)
  for _ = 1 to g.n - 1 do
    Array.iter (fun e ->
      if dist.(e.src) +. e.weight < dist.(e.dst) then begin
        dist.(e.dst) <- dist.(e.src) +. e.weight;
        pred.(e.dst) <- e.src
      end)
      g.edges
  done;

  (* one extra pass: any edge that STILL relaxes lies on/just after a
     negative cycle. Remember one such vertex. *)
  let hit = ref (-1) in
  Array.iter (fun e ->
    if dist.(e.src) +. e.weight < dist.(e.dst) then begin
      dist.(e.dst) <- dist.(e.src) +. e.weight;
      pred.(e.dst) <- e.src;
      hit := e.dst
    end)
    g.edges;

  match !hit with
  | -1 -> None                              (* no negative cycle = no arbitrage *)
  | v  ->
      (* Step the predecessor chain n times. The cycle is at most n long, so
         after n hops we are guaranteed to be standing ON it (not merely on a
         tail that leads into it). *)
      let x = ref v in
      for _ = 1 to g.n do x := pred.(!x) done;

      (* Follow predecessors from that on-cycle node until we return to it.
         We prepend as we go; because pred walks edges backwards, prepending
         flips the result back into forward trade order. *)
      let start = !x in
      let rec collect acc node =
        if node = start && acc <> [] then acc
        else collect (node :: acc) pred.(node)
      in
      Some (collect [] start)

(*  report an arbitrage cycle  *)

(* find the rate on the edge u -> v (assumes one edge per ordered pair) *)
let rate_between (g : graph) u v =
  let r = ref nan in
  Array.iter (fun e -> if e.src = u && e.dst = v then r := e.rate) g.edges;
  !r

let report (g : graph) (cycle : int list) =
  let closed = cycle @ [ List.hd cycle ] in          (* repeat start to close loop *)
  let path   = List.map (fun i -> g.names.(i)) closed in
  Printf.printf "Arbitrage found:  %s\n" (String.concat " -> " path);

  (* multiply the rates around the loop *)
  let rec product = function
    | u :: (v :: _ as rest) -> rate_between g u v *. product rest
    | _ -> 1.0
  in
  let mult = product closed in
  Printf.printf "Profit multiplier: %.6f  (%+.4f%% per loop)\n"
    mult ((mult -. 1.0) *. 100.0)

(*  main  *)

let () =
  let path = if Array.length Sys.argv > 1 then Sys.argv.(1) else "data/rates.csv" in
  let g = load_graph path in
  Printf.printf "Loaded %d currencies, %d rates from %s\n"
    g.n (Array.length g.edges) path;
  match find_negative_cycle g with
  | None       -> Printf.printf "No arbitrage opportunity.\n"
  | Some cycle -> report g cycle
