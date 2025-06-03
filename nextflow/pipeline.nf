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


process translate_B02 {
    
    // Define the input for the process
    input:
      tuple path(safe), val(ID)

    // Define the output for the process
    output:
      tuple path('B02_20m.tif'), val(ID)

    // Define the script to be executed
    script:
      """
      B02=`find -L '$safe' -name '*B02_10m.jp2'`
      gdal_translate -tr 20 20 -r 'average' \$B02 B02_20m.tif
      """

}

process translate_B03 {
    
    // Define the input for the process
    input:
      tuple path(safe), val(ID)

    // Define the output for the process
    output:
      tuple path('B03_20m.tif'), val(ID)

    // Define the script to be executed
    script:
      """
      B03=`find -L '$safe' -name '*B03_10m.jp2'`
      gdal_translate -tr 20 20 -r 'average' \$B03 B03_20m.tif
      """

}

process translate_B04 {
    
    // Define the input for the process
    input:
      tuple path(safe), val(ID)

    // Define the output for the process
    output:
      tuple path('B04_20m.tif'), val(ID)

    // Define the script to be executed
    script:
      """
      B04=`find -L '$safe' -name '*B04_10m.jp2'`
      gdal_translate -tr 20 20 -r 'average' \$B04 B04_20m.tif
      """

}

process translate_B08 {
    
    // Define the input for the process
    input:
      tuple path(safe), val(ID)

    // Define the output for the process
    output:
      tuple path('B08_20m.tif'), val(ID)

    // Define the script to be executed
    script:
      """
      B08=`find -L '$safe' -name '*B08_10m.jp2'`
      gdal_translate -tr 20 20 -r 'average' \$B08 B08_20m.tif
      """

}

// the 20m bands just need to be copied into our nextflow work structure

process emit_B05 {

    input:
        tuple path(safe),  val(ID)

    output:
        tuple path('B05_20m.tif'), val(ID)

    script:
    """
    B05=`find -L '$safe' -name '*B05_20m.jp2'`
    cp \$B05 B05_20m.tif
    """

} 

process emit_B06 {

    input:
        tuple path(safe), val(ID)

    output:
        tuple path('B06_20m.tif'), val(ID)

    script:
    """
    B06=`find -L '$safe' -name '*B06_20m.jp2'`
    cp \$B06 B06_20m.tif
    """

} 

process emit_B07 {

    input:
        tuple path(safe), val(ID)

    output:
        tuple path('B07_20m.tif'), val(ID)

    script:
    """
    B07=`find -L '$safe' -name '*B07_20m.jp2'`
    cp \$B07 B07_20m.tif
    """

} 

process emit_B8A {

    input:
        tuple path(safe), val(ID)

    output:
        tuple path('B8A_20m.tif'), val(ID)

    script:
    """
    B8A=`find -L '$safe' -name '*B8A_20m.jp2'`
    cp \$B8A B8A_20m.tif
    """

} 

process emit_B11 {

    input:
        tuple path(safe), val(ID)

    output:
        tuple path('B11_20m.tif'), val(ID)

    script:
    """
    B11=`find -L '$safe' -name '*B11_20m.jp2'`
    cp \$B11 B11_20m.tif
    """

} 

process emit_B12 {

    input:
        tuple path(safe), val(ID)

    output:
        tuple path('B12_20m.tif'), val(ID)

    script:
    """
    B12=`find -L '$safe' -name '*B12_20m.jp2'`
    cp \$B12 B12_20m.tif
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
    gdal_calc.py -A B08* -B B04* --calc '(A-B)/(A+B)*10000' --outfile ndvi.tif
    """
}

process layerstack {

    input:
        tuple path(allfiles), val(ID)

    output:
        tuple path('layerstack.tif'), val(ID)

    script:
    """
    gdal_merge.py -o layerstack.tif -seperate -co INTERLEAVE=BAND B02* B03* B04* B05* B06* B07* B08* B8A* B11* B12* ndvi*
    """
}





workflow {


    s2_files = Channel.fromPath(params.input.s2)
    | map { [ it, it.baseName ] } // it = iterator; map maps a function to each output, in this case creates a tuple consisting of [output, output.name]
        // we create this tuple to track an ID over multiple processes to layerstack the bands according to their original image
     //| view // shows output of the channel

    allbands = unzip(s2_files)
    | (translate_B02 & translate_B03 & translate_B04 & translate_B08 & emit_B05 & emit_B06 & emit_B07 & emit_B8A & emit_B11 & emit_B12)
    | mix // channels multiple outputs into one
    | rescale

    ndvi = allbands
    | filter { tuple -> tuple[0].name.contains('B04') || tuple[0].name.contains('B08') }
    | groupTuple(by: 1)
    | calc_ndvi

    merge = allbands.mix(ndvi)


    /* Final layerstack contains (all at 20 m resolution):
     Band 1 = B02 (Blue, 490 nm)
     Band 2 = B03 (Green, 560 nm)
     Band 3 = B04 (Red, 665 nm)
     Band 4 = B05 (Red Edge 1, 705 nm)
     Band 5 = B06 (Red Edge 2, 740 nm)
     Band 6 = B07 (Red Edge 3, 783 nm)
     Band 7 = B08 (NIR, 842 nm)
     Band 8 = B8A (NIR Narrow, 865 nm)
     Band 9 = B11 (SWIR 1, 1610 nm)
     Band 10 = B12 (SWIR 2, 2190 nm)
     Band 11 = NDVI (scaled × 10000) */
    stack = merge
    | groupTuple(by: 1)
    | layerstack
    // | view
    
}
