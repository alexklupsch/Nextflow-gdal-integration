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

process translate_band {
    input:
        tuple path(safe), val(bandname), val(bandpattern), val(ID)

    output:
        tuple path("${bandname}.tif"), val(ID)

    script:
    """
    FILE=\$(find -L '$safe' -name '*${bandpattern}_10m.jp2')
    gdal_translate -tr 20 20 -r 'average' \$FILE ${bandname}.tif
    """
}

process emit_band {
    input:
        tuple path(safe), val(bandname), val(bandpattern), val(ID)

    output:
        tuple path("${bandname}.tif"), val(ID)

    script:
    """
    FILE=\$(find -L '$safe' -name '*${bandpattern}_20m.jp2')
    cp "\$FILE" ${bandname}.tif
    """
}

process rescale {
    input:
        tuple path(singleband), val(ID)

    output:
        tuple path('*-rescale.tif'), val(ID)

    script:
    """
    gdal_calc.py --calc 'A-1000' -A '$singleband' --outfile '$singleband'-rescale.tif --allBands A --type Int16
    """
}

process calc_ndvi {
    input:
        tuple path(rednirfiles), val(ID)

    output:
        tuple path('ndvi.tif'), val(ID)

    script:
    """
    gdal_calc.py -A nir2* -B red* --calc '(A-B)/(A+B)*10000' --outfile ndvi.tif
    """
}

process layerstack {
    input:
        tuple path(allfiles), val(ID)

    output:
        tuple path('layerstack.tif'), val(ID)

    script:
    """
    gdal_merge.py -o layerstack.tif -separate -co INTERLEAVE=BAND blue* green* red* re1* re2* re3* nir1* nir2* swir1* swir2* ndvi*
    """
}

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
    unzipped = unzip(s2_files)

    // 3️ Define band processing info
    bands_10m = [
        ['blue',  'B02'],
        ['green', 'B03'],
        ['red',   'B04'],
        ['nir2',  'B08']
    ]
    bands_20m = [
        ['re1',   'B05'],
        ['re2',   'B06'],
        ['re3',   'B07'],
        ['nir1',  'B8A'],
        ['swir1', 'B11'],
        ['swir2', 'B12']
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

    // 8️ Combine everything and create final layerstack
    merge = allbands.mix(ndvi)
    merge
        .groupTuple(by: 1)
        | layerstack
        | view
}
