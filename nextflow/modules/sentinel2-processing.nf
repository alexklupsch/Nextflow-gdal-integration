#!/usr/bin/env nextflow



/*
 * This module entails all processes for preprocessing the Sentinel 2 images:
 *  - unzip
 *  - translate_band
 *  - emit_band
 *  - mask_clouds
 *  - rescale
 *  - calc_ndvi
 *  - mask_ndvi
 *  - layerstack
 *  - composite
 *  - mosaic
 */

process unzip {
    // unzips original sentinel2*.safe.zip-files
    input:
        tuple path(zipfile), val(ID)

    output:
        tuple path('*.SAFE'), val(ID)

    script:
    """
    unzip '$zipfile'
    """
}

process translate_band {
    // translates 10m bands to 20m with compression
    label 'gdal'

    input:
        tuple path(safe), val(bandname), val(bandpattern), val(ID)

    output:
        tuple path("${bandname}.tif"), path(safe), val(ID)

    script:
    """
    FILE=\$(find -L '$safe' -name '*${bandpattern}_10m.jp2')
    gdal_translate \\
        -tr 20 20 \\
        -r average \\
        -co COMPRESS=ZSTD \\
        -co PREDICTOR=2 \\
        "\$FILE" "${bandname}.tif"
    """
}

process emit_band {
    // emits 20m bands into workspace
    input:
        tuple path(safe), val(bandname), val(bandpattern), val(ID)

    output:
        tuple path("${bandname}.tif"), path(safe), val(ID)

    script:
    """
    FILE=\$(find -L '$safe' -name '*${bandpattern}_20m.jp2')
    cp "\$FILE" "${bandname}.tif"
    """
}

process calc_cloudmask {
    // create a cloud mask for an image based on SCL not in [3,8,9]
    input: 
        tuple path(safe), val(ID)

    output:
        tuple path("cloudmask.tif"), val(ID)

    script:
    """
    SCL_FILE=\$(find -L '$safe' -name '*SCL_20m.jp2')
    gdal_calc.py \\
        --calc "A*(A!=3)*(A!=8)*(A!=9)" \\
        -A "\$SCL_FILE" \\
        --outfile "cloudmask.tif" \\
        --type=Byte  
    """
}

process mask_clouds {
    // apply cloud mask to layerstack
    input:
        tuple path(singleband), path(cloudmask), val(ID)
    
    output:
        tuple path("*-cloudmasked.tif"), val(ID)

    script:
    """
    gdal_calc.py \\
        --calc "A * B" \\
        -A "$singleband" \\
        -B "$cloudmask" \\
        --type Int16 \\
        --co COMPRESS=ZSTD \\
        --co PREDICTOR=2 \\
        --outfile "${singlebands.baseName}-cloudmasked.tif" \\
    """
}

process rescale {
    // removes offset of data, keeps scaling to 10,000
    label 'gdal'

    input:
        tuple path(singleband), val(ID)

    output:
        tuple path('*-rescale.tif'), val(ID)

    script:
    """
    gdal_calc.py \\
        --calc 'A.astype(numpy.float64)-1000' \\
        -A "$singleband" \\
        --allBands A \\
        --type Int16 \\
        --co COMPRESS=ZSTD \\
        --co PREDICTOR=2 \\
        --outfile "${singleband.baseName}-rescale.tif"
    """
}

process calc_ndvi {
    // calculates ndvi
    label 'gdal'

    input:
        tuple path(rednirfiles), val(ID)

    output:
        tuple path('ndvi.tif'), val(ID)

    script:
    """
    gdal_calc.py \\
        --calc '(A-B)/(A+B)*10000' \\
        -A nir2* \\
        -B red* \\
        --co COMPRESS=ZSTD \\
        --co PREDICTOR=2 \\
        --outfile ndvi.tif
    """
}

process mask_ndvi {
    // masks ndvi > 3000
    label 'gdal'

    input:
        tuple path(ndvi), val(ID)

    output:
        tuple path('ndvi_masked.tif'), val(ID)

    script:
    """
    gdal_calc.py \\
        --calc 'A*(A>3000)' \\
        -A "${ndvi}" \\
        --co COMPRESS=ZSTD \\
        --co PREDICTOR=2 \\
        --outfile ndvi_masked.tif
    """
}

process layerstack {
    // stacks 10 sentinel bands + masked ndvi
    label 'gdal'

    input:
        tuple path(allfiles), val(ID)

    output:
        tuple path("${ID}-lstack.tif"), val(ID)

    script:
    """
    gdal_merge.py \\
        blue* green* red* re1* re2* re3* \\
        nir1* nir2* swir1* swir2* ndvi_masked* \\
        -separate \\
        -co INTERLEAVE=BAND \\
        -co COMPRESS=ZSTD \\
        -co PREDICTOR=2 \\
        -o ${ID}-lstack.tif
    """
}

process composite {
    /* maximum ndvi-compositing of the 10 Sentinel 2 Bands
       based on masked ndvi */ 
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

process warp {
    
    label 'gdal'
    
    input:
        tuple path(singleband), val(ID)

    output:
        tuple path('*-warped.tif'), val(ID)

    script:
    """
    gdalwarp \\
        -ot Int16 \\
        -r cubic \\
        -tr 20 20 \\
        -t_srs $params.srs \\
        -co COMPRESS=ZSTD \\
        -co PREDICTOR=2 \\
        '$singleband' '$singleband'-warped.tif
    """
}


process mosaic {
    // mosaic multiple Sentinel 2 Tiles
    label 'gdal'

    publishDir "$params.output", mode: 'copy'   

    input:
        tuple path(alltiles), val(name)

    output:
        tuple path("${name}-mosaic.tif"), val(name)

    script:
     """
    gdal_merge.py \\
        -o ${name}-mosaic.tif \\
        *.tif \\
        -co INTERLEAVE=BAND \\
        -co BIGTIFF=YES \\
        -co COMPRESS=ZSTD \\
        -co PREDICTOR=2 
    gdaladdo ${name}-mosaic.tif --config COMPRESS_OVERVIEW ZSTD
    """

}

process cog {
    // translate file to Cloud Optimized GeoTIFF (COG)
    label 'gdal'

    publishDir "$params.output", mode: 'copy'   

    input:
        tuple path(mosaic), val(name)

    output:
        tuple path("${name}-cog.tif"), val(name)

    script:
    """     
    gdal_translate "${mosaic}" "${name}-cog.tif" \\
        -of COG \\
        -co COMPRESS=ZSTD \\
        -co PREDICTOR=2 \\
        -co BIGTIFF=YES \\
        -co INTERLEAVE=BAND
    """
}