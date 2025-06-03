#!/usr/bin/env nextflow

/*
 * Sentinel-2 Processing Pipeline
 * This Nextflow pipeline performs the following:
 * - Unzips Sentinel-2 `.zip` products
 * - Extracts or translates specific bands to 20m resolution GeoTIFFs
 * - Rescales bands (shifting digital numbers by -1000)
 * - Calculates NDVI (Normalized Difference Vegetation Index)
 * - Creates a final multiband layerstack including all processed bands
 */

//////////////////////////////////////////////////
// PROCESS DEFINITIONS
//////////////////////////////////////////////////

// UNZIP: Unpacks Sentinel-2 ZIP files into .SAFE directories
process unzip {

    input:
        tuple path(zipfile), val(ID)

    output:
        tuple path('*.SAFE'), val(ID)

    script:
    """
    unzip '$zipfile'
    """
}

// TRANSLATE_BAND: Converts 10m bands to 20m resolution using GDAL
process translate_band {

    tag "$band"  // Log-friendly identifier per run

    input:
        tuple path(safe), val(ID), val(band)

    output:
        tuple path("${band}_20m.tif"), val(ID)

    script:
    """
    FILE=\$(find -L '$safe' -name '*${band}_10m.jp2')
    gdal_translate -tr 20 20 -r 'average' \$FILE ${band}_20m.tif
    """
}

// EMIT_BAND: Simply copies 20m resolution bands into the pipeline structure
process emit_band {

    tag "$band"

    input:
        tuple path(safe), val(ID), val(band)

    output:
        tuple path("${band}_20m.tif"), val(ID)

    script:
    """
    FILE=\$(find -L '$safe' -name '*${band}_20m.jp2')
    cp \$FILE ${band}_20m.tif
    """
}

// RESCALE_BAND: Applies a -1000 offset to each band to convert digital numbers
process rescale_band {

    input:
        tuple path(singleband), val(ID)

    output:
        tuple path('*-rescale.tif'), val(ID)

    script:
    """
    gdal_calc.py --calc 'A-1000' -A '$singleband' --outfile '$singleband'-rescale.tif --allBands A --type Int16
    """
}

// CALC_NDVI: Computes the NDVI index using B08 (NIR) and B04 (Red)
process calc_ndvi {

    input:
        tuple path(rednirfiles), val(ID)

    output:
        tuple path('ndvi.tif'), val(ID)

    script:
    """
    gdal_calc.py -A B08* -B B04* --calc '(A-B)/(A+B)*10000' --outfile ndvi.tif
    """
}

// LAYERSTACK: Merges all individual bands and NDVI into one multi-band GeoTIFF
process layerstack {

    input:
        tuple path(allfiles), val(ID)

    output:
        tuple path('layerstack.tif'), val(ID)

    script:
    """
    gdal_merge.py -o layerstack.tif -separate -co INTERLEAVE=BAND B02* B03* B04* B05* B06* B07* B08* B8A* B11* B12* ndvi*
    """
}


//////////////////////////////////////////////////
// WORKFLOW DEFINITION
//////////////////////////////////////////////////

workflow {

    // Load Sentinel-2 zip files and tag with base filename as ID
    s2_files = Channel
        .fromPath(params.input.s2)
        .map { [ it, it.baseName ] }  // Tuple of (file path, ID)

    // Step 1: Unzip files to access .SAFE folder contents
    safe_files = unzip(s2_files)

    // Define which bands need translation vs. direct copy
    def translated_bands = ['B02', 'B03', 'B04', 'B08']           // 10m bands to be resampled
    def emitted_bands    = ['B05', 'B06', 'B07', 'B8A', 'B11', 'B12'] // 20m bands to be copied

    // Step 2: Translate selected bands from 10m to 20m resolution
    translated = safe_files
        .flatMap { safe, ID -> 
            translated_bands.collect { band -> tuple(safe, ID, band) }
        }
        | translate_band

    // Step 3: Copy 20m bands without resampling
    emitted = safe_files
        .flatMap { safe, ID -> 
            emitted_bands.collect { band -> tuple(safe, ID, band) }
        }
        | emit_band

    // Step 4: Rescale all bands (digital number offset -1000)
    allbands = (translated.mix(emitted))
        | rescale_band

    // Step 5: Calculate NDVI using B08 and B04 bands
    ndvi = allbands
        .filter { tuple -> tuple[0].name.contains('B04') || tuple[0].name.contains('B08') }
        .groupTuple(by: 1)  // Group by ID so we can pass both bands together
        | calc_ndvi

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
    stack = merge
        .groupTuple(by: 1)
        | layerstack
}

