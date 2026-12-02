(*
 * Copyright (c) Meta Platforms, Inc. and affiliates.
 *
 * This source code is licensed under the MIT license found in the
 * LICENSE file in the root directory of this source tree.
 *
 *)

external test : unit -> unit = "test"
external test_allocation_matches_runtime : int -> int = "test_allocation_matches_runtime"
external test_call_ocaml_from_rust : unit -> unit = "test_call_ocaml_from_rust"
external test_generation_increases_across_pool_sections : unit -> unit
  = "test_generation_increases_across_pool_sections"

let f_unit_to_unit (): unit = ()
let f_one_arg_to_unit (x: int) = assert (x = 3)
let f_sum_tuple ((x,y):int*int): int = x + y

let test_allocation_colours words =
  let major_cycles () = (Gc.quick_stat ()).Gc.major_collections in
  let sample () =
    let cycle = major_cycles () in
    let header = test_allocation_matches_runtime words in
    (cycle, header)
  in
  ignore (test_allocation_matches_runtime words);
  Gc.full_major ();
  let first = sample () in
  if Sys.(ocaml_release.major, ocaml_release.minor) >= (5, 5) then begin
    (* For a fixed size and tag, a header change within one major cycle
       witnesses the switch to marking. Colours also rotate between cycles. *)
    let rec advance remaining (previous_cycle, previous_header) =
      if remaining = 0 then
        failwith (Printf.sprintf "Missed an allocation phase for %d words" words);
      ignore (Sys.opaque_identity (Bytes.create 8192));
      ignore (Gc.major_slice 1024);
      Gc.minor ();
      let (cycle, header) = sample () in
      if header = previous_header || major_cycles () <> previous_cycle then
        advance (remaining - 1) (cycle, header)
    in
    advance 1000 first
  end

let () = begin
    print_endline "[ocamlpool_test][info]: start";

    Callback.register "f_unit_to_unit" f_unit_to_unit;
    Callback.register "f_one_arg_to_unit" f_one_arg_to_unit;
    Callback.register "f_sum_tuple" f_sum_tuple;

    (* Keep enough live data for marking to span multiple slices. *)
    let live = Array.init 20_000 (fun i -> ref i) in
    List.iter test_allocation_colours [1; 4096];
    ignore (Sys.opaque_identity live);

    test ();

    test_generation_increases_across_pool_sections ();

    test_call_ocaml_from_rust ();

    print_endline "[ocamlpool_test][info]: finish"
end
