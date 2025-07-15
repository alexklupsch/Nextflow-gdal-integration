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
// process unzip {

//     input:
//         tuple path(zipfile), val(ID)

//     output:
//         tuple path('*.SAFE'), val(ID)

//     script:
//     """
//     unzip '$zipfile'
//     """
// }


// TRANSLATE_BAND: Converts 10m bands to 20m resolution using GDAL
process translate_band {

    label 'gdal'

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

    label 'gdal'

    input:
        tuple path(singleband), val(ID)

    output:
        tuple path('*-rescale.tif'), val(ID)

    script:
    """
    gdal_calc.py --calc 'A.astype(numpy.float64)-1000' -A ${singleband} --outfile ${singleband}-rescale.tif --allBands A --type Int16
    """
}

// WARP: Warps the single band to a specified SRS and resolution
process warp {
    
    label 'gdal'
    
    input:
        tuple path(singleband), val(ID)

    output:
        tuple path('*-warped.tif'), val(ID)

    script:
    """
    gdalwarp -ot Int16 -r cubic -tr 20 20 -t_srs $params.srs ${singleband} ${singleband}-warped.tif
    """
}

// CALC_NDVI: Computes the NDVI index using B08 (NIR) and B04 (Red)
process calc_ndvi {

    label 'gdal'

    input:
        tuple path(rednirfiles), val(ID)

    output:
        tuple path('ndvi.tif'), val(ID)

    script:
    """
    gdal_calc.py -A B08* -B B04* --calc '(A-B)/(A+B)*10000' --outfile ndvi.tif
    """
}

// MASK_NDVI: Masks NDVI values to keep only those above a threshold (e.g., 3000)
process mask_ndvi {

    label 'gdal'

    input:
        tuple path(ndvi), val(ID)

    output:
        tuple path('ndvi_masked.tif'), val(ID)

    script:
    """
    gdal_calc.py --calc 'A*(A>3000)' -A ${ndvi} --outfile ndvi_masked.tif
    """
}

// LAYERSTACK: Merges all individual bands and NDVI into one multi-band GeoTIFF
process layerstack {

    label 'gdal'

    input:
        tuple path(allfiles), val(ID)

    output:
        tuple path("${ID}-layerstack.tif"), val(ID)

    script:
    """
    gdal_merge.py -o ${ID}-layerstack.tif -separate -co INTERLEAVE=BAND B02* B03* B04* B05* B06* B07* B08* B8A* B11* B12* ndvi_masked*
    """
}

// COMPOSITE: Creates a maximum ndvi 
process composite {

    label 'binary'

    input:
        tuple path(allfiles), val(ID), val(tile)

    output:
        tuple path("${tile}-composite.tif"), val(tile)

    script:
    """
    max-ndvi *.tif -o ${tile}-composite.tif 
    """
}

// MOSAIC: Merges all tiles into a single mosaic GeoTIFF
process mosaic {

    label 'gdal'

    publishDir "$params.output.s2_belgium_test", mode: 'copy'

    input:
        tuple path(alltiles), val(name)

    output:
        tuple path("${name}-mosaic.tif"), val(name)

    script:
    """
    gdal_merge.py -o ${name}-mosaic.tif -co INTERLEAVE=BAND *.tif
    """
}


