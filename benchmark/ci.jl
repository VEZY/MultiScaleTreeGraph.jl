# Keep PR measurements bounded without constructing the large local tiers.
using BenchmarkTools
using MultiScaleTreeGraph
include("test-row-mutation-topology-benchmark.jl")
using .A1RowMutationTopologyBenchmarks: build_a1_benchmark_suite!

const SUITE = BenchmarkGroup()
build_a1_benchmark_suite!(SUITE)

const CI_INPUT = joinpath(@__DIR__, "..", "test", "files", "openalea", "test12_wij10.mtg")
SUITE["read_mtg"] = @benchmarkable read_mtg($CI_INPUT) samples=20 evals=1
