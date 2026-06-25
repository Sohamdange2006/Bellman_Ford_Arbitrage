# Bellman-Ford FX Arbitrage Detector

Finds triangular (and longer) arbitrage in a set of foreign-exchange rates by
modeling the market as a directed graph and searching for a negative-weight
cycle with Bellman-Ford.

## The idea

Each currency is a node. A rate `r` from `A` to `B` is a directed edge
`A -> B` with weight `-log(r)`. Around any cycle the rates multiply, so

    r1 * r2 * ... * rk > 1

means trading the loop returns more than you started with — an arbitrage.
Taking `-log` turns the product into a sum and flips the test into

    (-log r1) + ... + (-log rk) < 0

a **negative-weight cycle**, which Bellman-Ford detects.

## What it does

- Loads rates from a `FROM,TO,RATE` CSV.
- Runs Bellman-Ford with all distances initialized to 0 (equivalent to a
  virtual source into every node), so a negative cycle anywhere is found.
- Recovers the actual cycle via predecessor walking, not just yes/no.
- Prints the currency loop and the profit multiplier.

## Build & run

Needs OCaml + dune (`opam install dune`).

    dune build
    dune exec ./bin/main.exe -- data/rates.csv

Without dune:

    ocamlopt bin/main.ml -o arb && ./arb data/rates.csv

## Example

`data/rates.csv` has a deliberate arbitrage
(`USD -> EUR -> GBP -> USD = 0.90 * 0.80 * 1.50 = 1.08`):

    Loaded 4 currencies, 8 rates from data/rates.csv
    Arbitrage found:  GBP -> USD -> EUR -> GBP
    Profit multiplier: 1.080000  (+8.0000% per loop)

The loop is reported starting from whichever node the search lands on; it is
the same cycle and the same 8% profit. `data/rates_noarb.csv` prints
`No arbitrage opportunity.`

## Notes

- Relaxation is O(V*E).
- Rates near exact break-even can trip floating-point rounding; real data may
  want a small epsilon on the relaxation test. The sample data has margin so
  detection is unambiguous.
