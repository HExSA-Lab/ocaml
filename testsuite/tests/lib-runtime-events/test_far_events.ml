(* TEST
 include runtime_events;
*)

(* The far-memory spans and counters are emitted: promotion into far
   memory, far-to-near pointers found by marking, far migration and far
   defragmentation during compaction, and the far sub-heap's size. *)

open Runtime_events

external is_far_value : 'a -> bool = "caml_is_far_value"

let counters = Hashtbl.create 50
let begins = Hashtbl.create 50
let ends = Hashtbl.create 50

let runtime_counter _domain _ts name v = Hashtbl.add counters name v
let runtime_begin _domain _ts phase = Hashtbl.replace begins phase ()
let runtime_end _domain _ts phase = Hashtbl.replace ends phase ()

let max_counter c = List.fold_left max 0 (Hashtbl.find_all counters c)
let received c = Hashtbl.mem counters c

let () =
  start ();
  let cursor = create_cursor None in
  let callbacks =
    Callbacks.create ~runtime_counter ~runtime_begin ~runtime_end ()
  in
  (* Young values stored into far memory are promoted into far memory. *)
  let a = Array.make ~far:true 64 [] in
  for i = 0 to 63 do a.(i) <- [string_of_int i] done;
  Gc.minor ();
  assert (is_far_value a.(0));
  (* An old near value stored into far memory: marking finds the pointer. *)
  let old = List.init 100 string_of_int in
  Gc.full_major ();
  a.(1) <- old;
  Gc.full_major ();
  (* Compaction migrates it and defragments far memory. *)
  Gc.compact ();
  assert (is_far_value a.(1));
  ignore (read_poll cursor callbacks None);
  assert (max_counter EV_C_FAR_PROMOTED_WORDS > 0);
  assert (max_counter EV_C_FAR_EDGES > 0);
  assert (received EV_C_FAR_EDGES_RECORDED);
  assert (received EV_C_FAR_EDGES_OVERFLOW);
  assert (max_counter EV_C_FAR_EDGES_OVERFLOW = 0);
  assert (received EV_C_FAR_MIGRATE_SEEDS);
  assert (max_counter EV_C_FAR_MIGRATED_BLOCKS > 0);
  assert (max_counter EV_C_FAR_MIGRATED_WORDS > 0);
  assert (max_counter EV_C_FAR_HEAP_WORDS > 0);
  assert (max_counter EV_C_FAR_HEAP_LIVE_WORDS > 0);
  assert (received EV_C_FAR_HEAP_FRAG_WORDS);
  List.iter (fun p ->
      assert (Hashtbl.mem begins p);
      assert (Hashtbl.mem ends p))
    [EV_FAR_MIGRATE; EV_COMPACT_EVACUATE_FAR]
