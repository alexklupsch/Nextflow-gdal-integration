#!/usr/bin/env nextflow

/*
 * This workflow processes Sentinel-2 .SAFE archives:
 *  - It unzips them.
 *  - Translates the 10m bands.
 *  - Copies the 20m bands.
 *  - Rescales single bands.
 *  - Calculates NDVI from red and nir2 bands.
 *  - Combines everything into a single layerstack.
 *
 * The ID is used to keep track of which bands belong together from the same original .SAFE archive.
 * It is generated from the input file's basename (e.g. "S2C_MSIL2A_20250511T103641_N0511..."), and ensures that when merging or calculating NDVI, only bands from the same scene are combined.
 */


include { unzip as extract } from './modules/sentinel2-processing.nf'
include { 
    translate_band;
    emit_band 
} from './modules/sentinel2-processing.nf'
include { rescale } from './modules/sentinel2-processing.nf'
include { calc_ndvi } from './modules/sentinel2-processing.nf'
include { mask_ndvi } from './modules/sentinel2-processing.nf'
include { layerstack } from './modules/sentinel2-processing.nf'
include { composite } from './modules/sentinel2-processing.nf'

workflow {

    /*
    NextFlow Channel Operator explanations:
    * - .map — transform each item (e.g. add ID)
    * - .flatMap — expand each input to multiple outputs (one-to-many)
    * - .mix — merge channels into one
    * - .filter — keep only matching items
    * - .groupTuple(by: 1) — group by second element (ID)
    * -.view — print output
    */
    
    // 1️ Input SAFE zip files
    s2_files = Channel.fromPath(params.input.s2)
        .map { file -> tuple(file, file.baseName) }

    // 2️ Unzip
    unzipped = extract(s2_files)

    // 3️ Define band processing info
    bands_10m = [
        ['blue',  'B02'], ['green', 'B03'], ['red',   'B04'], ['nir2',  'B08']
    ]
    bands_20m = [
        ['re1',   'B05'], ['re2',   'B06'], ['re3',   'B07'], ['nir1',  'B8A'], ['swir1', 'B11'], ['swir2', 'B12']
    ]

    // 4️ Create jobs dynamically for translate_band and emit_band
    translate_jobs = unzipped.flatMap { safe, id ->
        bands_10m.collect { band_info -> tuple(safe, band_info[0], band_info[1], id) }
    }

    emit_jobs = unzipped.flatMap { safe, id ->
        bands_20m.collect { band_info -> tuple(safe, band_info[0], band_info[1], id) }
    }

    // 5️ Run processes
    translated = translate_band(translate_jobs)
    emitted = emit_band(emit_jobs)

    // 6️ Merge translated and emitted bands
    allbands = translated.mix(emitted)
        | rescale

    // 7️ Calculate NDVI
    ndvi = allbands
        .filter { tuple -> tuple[0].name.contains('red') || tuple[0].name.contains('nir2') }
        .groupTuple(by: 1)
        | calc_ndvi
        | mask_ndvi

    // 8️ Combine everything and create final layerstack
    merge = allbands.mix(ndvi)
    merge
        .groupTuple(by: 1)
        | layerstack
        | map { [ it[0], it[1], it[1].substring(38,44) ] } // Extract ID from filename
        | groupTuple(by: 2)
        | composite
        | view
}
