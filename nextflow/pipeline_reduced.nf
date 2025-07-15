#!/usr/bin/env nextflow
nextflow.enable.dsl = 2

/*
 * Reduced Sentinel-2 Processing Pipeline
 * This Nextflow pipeline performs the following:
 * - Unzips Sentinel-2 `.zip` products
 * - Extracts or translates specific bands to 20m resolution GeoTIFFs
 * - Rescales bands (shifting digital numbers by -1000)
 * - Calculates NDVI (Normalized Difference Vegetation Index)
 * - Creates a final multiband layerstack including all processed bands
 */

//////////////////////////////////////////////////
// WORKFLOW DEFINITION
//////////////////////////////////////////////////

include { 
    // unzip;
    translate_band;
    emit_band;
    rescale_band;
    warp;
    calc_ndvi;
    mask_ndvi;
    layerstack;
    composite;
    mosaic
} from './modules/s2processing.nf'


include { 
    generate_parameters;
    split_parameters;
    simulate_rtm;
    resample_simulation;
    merge_simulations;
    invert_rtm
} from './modules/prosail.nf'

workflow {

    // Load Sentinel-2 zip files and tag with base filename as ID
    s2_files = Channel
        .fromPath(params.input.s2_belgium_test, type: 'dir')
        .map { [ it, it.baseName ] }  // Tuple of (file path, ID)
        // | view

    // Step 1: Unzip files to access .SAFE folder contents
    // safe_files = unzip(s2_files)

    // Define which bands need translation vs. direct copy
    def translated_bands = ['B02', 'B03', 'B04', 'B08']           // 10m bands to be resampled
    def emitted_bands    = ['B05', 'B06', 'B07', 'B8A', 'B11', 'B12'] // 20m bands to be copied

    // Step 2: Translate selected bands from 10m to 20m resolution
    translated = s2_files
        .flatMap { safe, ID -> 
            translated_bands.collect { band -> tuple(safe, ID, band) }
        }
        | translate_band
        // | view

    // Step 3: Copy 20m bands without resampling
    emitted = s2_files
        .flatMap { safe, ID -> 
            emitted_bands.collect { band -> tuple(safe, ID, band) }
        }
        | emit_band
        // | view

    // Step 4: Rescale all bands (digital number offset -1000) and warp to common SRS
    allbands = (translated.mix(emitted))
        | rescale_band
        | warp
        // | view

    // Step 5: Calculate NDVI using B08 and B04 bands
    ndvi = allbands
        .filter { tuple -> tuple[0].name.contains('B04') || tuple[0].name.contains('B08') }
        .groupTuple(by: 1)  // Group by ID so we can pass both bands together
        | calc_ndvi
        | mask_ndvi  // Apply mask to NDVI values
        // | view

    // Step 6: Combine all rescaled bands and NDVI for final output
    merge = allbands.mix(ndvi)

    // Step 7: Generate a final multiband GeoTIFF stack
    /* 
    Final layerstack contains (all at 20 m resolution):
        Band 1 = B02 (Blue, 490 nm)
        Band 2 = B03 (Green, 560 nm)
        Band 3 = B04 (Red, 665 nm)
        Band 4 = B05 (Red Edge 1, 705 nm)
        Band 5 = B06 (Red Edge 2, 740 nm)
        Band 6 = B07 (Red Edge 3, 783 nm)
        Band 7 = B08 (NIR, 842 nm)
        Band 8 = B8A (NIR Narrow, 865 nm)S
        Band 9 = B11 (SWIR 1, 1610 nm)
        Band 10 = B12 (SWIR 2, 2190 nm)
        Band 11 = NDVI (scaled × 10000) 
    */
    composites = merge
        .groupTuple(by: 1)
        | layerstack
        | map { [ it[0], it[1], it[1].substring(38, 44) ] }  // Extract the tile from filename
        | groupTuple(by: 2)  // Group by tile for final output
        | composite
        // | view

    // Step 8: Generate simulation parameters for prosail
    parameters = generate_parameters()
        // | view

    // Step 9: Simulate reflectance using PROSAIL model
    spectral_response = Channel.fromPath(params.input.spectral_response)
    
    simulation = parameters
        | split_parameters // 
        | flatten
        | simulate_rtm
        | combine(spectral_response)
        | resample_simulation
        | collect
        | merge_simulations
        | combine(parameters)
        | combine(composites)
        | invert_rtm
        // | view

    composites
        | map { [ it[0], "reflectance" ] }
        | mix (
            simulation
            | map { [ it[0], "simulation" ] }
        )
        | groupTuple(by: 1)
        | view
        | mosaic
        // | view   
}

