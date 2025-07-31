#!/usr/bin/env nextflow
nextflow.enable.dsl=2

/*
 * Sentinel-2 processing workflow:
 *  - Unzip
 *  - Translate 10m bands
 *  - Copy 20m bands
 *  - Rescale bands
 *  - Calculate and mask NDVI
 *  - Stack all bands
 *  - Simulate/invert PROSAIL RTM
 *  - Create mosaics
 */

include { unzip as extract } from './modules/sentinel2-processing.nf'             // unzip .SAFE archives
include { translate_band; emit_band } from './modules/sentinel2-processing.nf'    // process bands
include { rescale } from './modules/sentinel2-processing.nf'                      // normalize band values
include { calc_cloudmask } from './modules/sentinel2-processing.nf'               // create Cloud mask
include { mask_clouds } from './modules/sentinel2-processing.nf'                  // apply Cloud mask
include { calc_ndvi } from './modules/sentinel2-processing.nf'                    // compute NDVI
include { mask_ndvi } from './modules/sentinel2-processing.nf'                    // apply NDVI mask
include { layerstack } from './modules/sentinel2-processing.nf'                   // stack bands
include { composite } from './modules/sentinel2-processing.nf'                    // combine tiles
include { generate_parameters } from './modules/prosail.nf'                       // generate PROSAIL input
include { split_parameters } from './modules/prosail.nf'                          // split param sets
include { simulate_rtm } from './modules/prosail.nf'                              // run PROSAIL
include { resample_simulation } from './modules/prosail.nf'                       // match S2 resolution
include { merge_simulations } from './modules/prosail.nf'                         // merge outputs
include { invert_rtm } from './modules/prosail.nf'                                // inversion step
include { mosaic } from './modules/sentinel2-processing.nf'                       // create mosaics
include { cog } from './modules/sentinel2-processing.nf'                          // translate to cog                          
include { warp } from './modules/sentinel2-processing.nf'                         // set epsg, resolution, data type

workflow {

    // Load input SAFE files
    files = Channel.fromPath(params.input.belgium2018, type: 'dir')
        .map { [ it, it.baseName] }

    bands_10m = [
        ['blue',  'B02'], ['green', 'B03'], ['red',   'B04'], ['nir2',  'B08']
    ]
    bands_20m = [
        ['re1',   'B05'], ['re2',   'B06'], ['re3',   'B07'], ['nir1',  'B8A'], ['swir1', 'B11'], ['swir2', 'B12']
    ]

    // create cloud mask 
    cloud_mask = calc_cloudmask(files)

    // prepare jobs for 10m bands
    translate_jobs = files.flatMap { safe, id ->
        bands_10m.collect { band_info -> tuple(safe, band_info[0], band_info[1], id) }
    }

    // prepare jobs for 20m bands
    emit_jobs = files.flatMap { safe, id ->
        bands_20m.collect { band_info -> tuple(safe, band_info[0], band_info[1], id) }
    }

    // run band translation
    translated = translate_band(translate_jobs)

    // run band copy
    emitted = emit_band(emit_jobs)
    

    // combine, apply cloud mask and rescale all bands
    allbands = translated.mix(emitted)
        | rescale
        | mask_clouds
        | warp

    // select red/nir2 bands → NDVI
    ndvi = allbands
        .filter { tuple -> tuple[0].name.contains('red') || tuple[0].name.contains('nir2') }
        .groupTuple(by: 1)
        | calc_ndvi
        | mask_ndvi

    // stack bands + NDVI
    merge = allbands.mix(ndvi)
    composites = merge
        .groupTuple(by: 1)
        | layerstack
        | map { [ it[0], it[1], it[1].substring(38,44) ] } // extract scene ID
        | groupTuple(by: 2)
        | composite

    // generate PROSAIL parameters
    parameters = generate_parameters()

    // simulate RTM from params
    simulation = parameters
    | split_parameters          // split into smaller jobs
    | flatten                   // remove nested structure
    | simulate_rtm             // run forward model
    | combine(Channel.fromPath(params.input.spectral_response)) // add SRF
    | resample_simulation      // match sensor bands
    | collect                  // gather all
    | merge_simulations        // single result file
    | combine(parameters)      // link with inputs
    | combine(composites)      // link with imagery
    | invert_rtm               // run inversion

    // merge composites + RTM into mosaic
    composites
    | map { [ it[0], "reflectance" ] }
    | mix (
        simulation
        | map { [ it[0],  "simulation" ] }
    )
    | groupTuple(by: 1)
    | mosaic
    //| cog                    
    | view   // print final output
}