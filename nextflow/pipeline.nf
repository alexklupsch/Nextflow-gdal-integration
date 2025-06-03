#!usr/bin/env nextflow


process unzip {

    input:
        tuple path(zipfile), val(ID)
        // path zipfile needs to be changed to tuple path(zipline), val(ID) -> syntax change for path -> path()

    output:
        tuple path('*.SAFE'), val(ID) 

    script:
    """
    unzip '$zipfile'
    """

}


process translate_blue {

    input:
        tuple path(safe),  val(ID)

    output:
        tuple path('blue.tif'), val(ID)

    script:
    """
    BLUE=`find -L '$safe' -name '*B02_10m.jp2'`
    gdal_translate -tr 20 20 -r 'average' \$BLUE blue.tif
    """

} 

process translate_green {

    input:
        tuple path(safe),  val(ID)

    output:
        tuple path('green.tif'), val(ID)

    script:
    """
    GREEN=`find -L '$safe' -name '*B03_10m.jp2'`
    gdal_translate -tr 20 20 -r 'average' \$GREEN green.tif
    """

} 

process translate_red {

    input:
        tuple path(safe),  val(ID)

    output:
        tuple path('red.tif'), val(ID)

    script:
    """
    RED=`find -L '$safe' -name '*B04_10m.jp2'`
    gdal_translate -tr 20 20 -r 'average' \$RED red.tif
    """

} 

process translate_nir2 {

    input:
        tuple path(safe),  val(ID)

    output:
        tuple path('nir2.tif'), val(ID)

    script:
    """
    NIR2=`find -L '$safe' -name '*B08_10m.jp2'`
    gdal_translate -tr 20 20 -r 'average' \$NIR2 nir2.tif
    """

} 

// the 20m bands just need to be copied into our nextflow work structure

process emit_re1 {

    input:
        tuple path(safe),  val(ID)

    output:
        tuple path('re1.tif'), val(ID)

    script:
    """
    RE1=`find -L '$safe' -name '*B05_20m.jp2'`
    cp \$RE1 re1.tif
    """

} 

process emit_re2 {

    input:
        tuple path(safe),  val(ID)

    output:
        tuple path('re2.tif'), val(ID)

    script:
    """
    RE2=`find -L '$safe' -name '*B06_20m.jp2'`
    cp \$RE2 re2.tif
    """

} 

process emit_re3 {

    input:
        tuple path(safe),  val(ID)

    output:
        tuple path('re3.tif'), val(ID)

    script:
    """
    RE3=`find -L '$safe' -name '*B07_20m.jp2'`
    cp \$RE3 re3.tif
    """

} 

process emit_nir1 {

    input:
        tuple path(safe),  val(ID)

    output:
        tuple path('nir1.tif'), val(ID)

    script:
    """
    NIR1=`find -L '$safe' -name '*B8A_20m.jp2'`
    cp \$NIR1 nir1.tif
    """

} 

process emit_swir1 {

    input:
        tuple path(safe),  val(ID)

    output:
        tuple path('swir1.tif'), val(ID)

    script:
    """
    SWIR1=`find -L '$safe' -name '*B11_20m.jp2'`
    cp \$SWIR1 swir1.tif
    """

} 

process emit_swir2 {

    input:
        tuple path(safe),  val(ID)

    output:
        tuple path('swir2.tif'), val(ID)

    script:
    """
    SWIR2=`find -L '$safe' -name '*B12_20m.jp2'`
    cp \$SWIR2 swir2.tif
    """

}  

process rescale {

    input:
        tuple path(singleband),  val(ID)

    output:
        tuple path('*-rescale.tif'), val(ID)

    script:
    """
    gdal_calc.py --calc 'A-1000' -A '$singleband' --outfile '$singleband'-rescale.tif --allBands A --type Int16
    """
}

process calc_ndvi {

    input:
        tuple path(rednirfiles),  val(ID)

    output:
        tuple path('ndvi.tif'), val(ID)

    script:
    """
    gdal_calc.py -A nir2* -B red* --calc '(A-B)/(A+B)*10000' --outfile ndvi.tif
    """
}

process layerstack {

    input:
        tuple path(allfiles),  val(ID)

    output:
        tuple path('layerstack.tif'), val(ID)

    script:
    """
    gdal_merge.py -o layerstack.tif -seperate -co INTERLEAVE=BAND blue* green* red* re1* re2* re3* nir1* nir2* swir1* swir2* ndvi*
    """
}

workflow {

    s2_files = Channel.fromPath(params.input.s2)
    | map { [ it, it.baseName ] } // it = iterator; map maps a function to each output, in this case creates a tuple consisting of [output, output.name]
        // we create this tuple to track an ID over multiple processes to layerstack the bands according to their original image
     //| view // shows output of the channel

    allbands = unzip(s2_files)
    | (translate_blue & translate_green & translate_red & translate_nir2 & emit_re1 & emit_re2 & emit_re3 & emit_nir1 & emit_swir1 & emit_swir2 )
    | mix // channels multiple outputs into one
    | rescale

    ndvi = allbands
    | filter { tuple -> tuple[0].name.contains('red') || tuple[0].name.contains('nir2') }
    | groupTuple(by: 1)
    | calc_ndvi

    merge = allbands.mix(ndvi)

    stack = merge
    | groupTuple(by: 1)
    | layerstack
    | view
    
}
