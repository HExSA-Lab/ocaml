(* TEST *)

(* Pointers from far memory to static data (constants compiled into the
   program, and atoms) are not far-to-near pointers: static data is never
   moved, so they must not make every major cycle end with a compaction.
   (In bytecode, the constants are heap blocks instead: they move into far
   memory once, after which there is nothing left to move.) *)

let k = (1, "static")

let () =
  let a = Array.make ~far:true 100 k in
  let e = Array.make ~far:true 10 [||] in
  let c0 = (Gc.quick_stat ()).compactions in
  for _ = 1 to 5 do Gc.full_major () done;
  let c = (Gc.quick_stat ()).compactions - c0 in
  assert (c <= 1);
  assert (a.(50) == k);
  assert (fst a.(99) = 1 && snd a.(0) = "static");
  assert (Array.length e.(9) = 0)
