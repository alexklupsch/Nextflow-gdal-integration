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
    create_cloud_mask;
    mask_clouds;
    warp;
    calc_ndvi;
    mask_ndvi;
    layerstack;
    composite;
    mosaic;
    crop;
    set_NoData_parallel;
    merge_bands;
    generate_maps;
    generate_stats;
    generate_report
} from './s2processing.nf'


include {
    generate_parameters;
    split_parameters;
    simulate_rtm;
    resample_simulation;
    merge_simulations;
    invert_rtm
} from './prosail.nf'


workflow s2prosail {
    take:
    input_files
    output_dir
    year


    main:
    s2_files = Channel
        .fromPath(input_files, type: 'dir')
        .map { [ it, it.baseName ] }  // Tuple of (file path, ID)


    def translated_bands = ['B02', 'B03', 'B04', 'B08']           // 10m bands to be resampled
    def emitted_bands    = ['B05', 'B06', 'B07', 'B8A', 'B11', 'B12'] // 20m bands to be copied


    translated = s2_files
        .flatMap { safe, ID -> 
            translated_bands.collect { band -> tuple(safe, ID, band) }
        }
        | translate_band


    emitted = s2_files
        .flatMap { safe, ID -> 
            emitted_bands.collect { band -> tuple(safe, ID, band) }
        }
        | emit_band


    allbands = translated.mix(emitted)
        | rescale_band
    

    cloud_mask = create_cloud_mask(s2_files)


    allbands_cloud_mask = allbands.combine(cloud_mask, by: 1)
        .map { id, band, cloud -> tuple(band, cloud, id) }
        | mask_clouds
        | warp


    ndvi = allbands_cloud_mask
        .filter { tuple -> tuple[0].name.contains('B04') || tuple[0].name.contains('B08') }
        .groupTuple(by: 1)  // Group by ID so we can pass both bands together
        | calc_ndvi
        | mask_ndvi  // Apply mask to NDVI values


    merge = allbands_cloud_mask.mix(ndvi)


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


    parameters = generate_parameters()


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


    mosaics = composites
        | map { [ it[0], "reflectance"] }
        | mix (
            simulation
            | map { [ it[0], "simulation"] }
        )
        | groupTuple(by: 1)
        | mosaic
        | map { [ it[0], it[1], params.input.belgium_boundary ] } 
        | crop
        | map { raster, type ->
            def bandCount = 
                type == "reflectance" ? 10 :
                type == "simulation" ? 7 :
                1  // default fallback
            (1..bandCount).collect { band ->
                [type, raster, band]
            }
        }
        | flatten()
        | collate(3) // Group back into tuples of 4
        | set_NoData_parallel
        | groupTuple(by: [0]) // Group by type
        | map { [ it[0], it[1], output_dir] }
        | merge_bands
        | map { [ it[0], it[1], it[2], year] }
        
    mosaics
        | generate_maps
        
    mosaics
        | generate_stats
        | generate_report
        // | view

        
    emit:
        mosaics
}
