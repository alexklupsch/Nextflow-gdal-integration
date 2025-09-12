#!/usr/bin/env nextflow
nextflow.enable.dsl = 2

include { 
  s2prosail as s2prosail_test;
  s2prosail as s2prosail_2018;
  s2prosail as s2prosail_2024
} from './modules/s2prosail.nf'

include {
  calc_difference_parallel as calc_difference;
  generate_maps;
  generate_stats;
  generate_report
} from './modules/bi-temporal.nf'

workflow {
    // s2prosail_test(
    //     params.input.s2_belgium_test,
    //     params.output.s2_belgium_test
    // )

    belgium_2018 = s2prosail_2018(
        params.input.s2_belgium_2018,
        params.output.s2_belgium_2018,
        2018
    )

    belgium_2024 = s2prosail_2024(
        params.input.s2_belgium_2024,
        params.output.s2_belgium_2024,
        2024
    )

    difference = belgium_2018.combine(belgium_2024, by: 1)
        | map { [ it[0], it[1], it[4] ] }
        | filter { it[0] == 'simulation' }
        | calc_difference

    difference
        | generate_maps

    difference
        | generate_stats
        | generate_report
}