#!usr/bin/env nextflow

process unzip {
    
    // Define the input for the process
    input:
      path zipfile

    // Define the output for the process
    output:
      path '*.SAFE'

    // Define the script to be executed
    script:
      """
      unzip '$zipfile' 
      """
      // > '$name-output'.txt

}


process translate_blue {
    
    // Define the input for the process
    input:
      path safe

    // Define the output for the process
    output:
      path 'B02_20m.tif'
      path ''

    // Define the script to be executed
    script:
      """
      B02=`find -L '$safe' -name '*B02_10m.jp2'`
      gdal_translate -tr 20 20 -r 'average' \$B02 B02_20m.tif
      """

}

process translate_green {
    
    // Define the input for the process
    input:
      path safe

    // Define the output for the process
    output:
      path 'B03_20m.tif'

    // Define the script to be executed
    script:
      """
      B03=`find -L '$safe' -name '*B03_10m.jp2'`
      gdal_translate -tr 20 20 -r 'average' \$B03 B03_20m.tif
      """

}

process translate_red {
    
    // Define the input for the process
    input:
      path safe

    // Define the output for the process
    output:
      path 'B04_20m.tif'
      path ''

    // Define the script to be executed
    script:
      """
      B04=`find -L '$safe' -name '*B04_10m.jp2'`
      gdal_translate -tr 20 20 -r 'average' \$B04 B04_20m.tif
      """

}

process translate_nir {
    
    // Define the input for the process
    input:
      path safe

    // Define the output for the process
    output:
      path 'B08_20m.tif'
      path ''

    // Define the script to be executed
    script:
      """
      B08=`find -L '$safe' -name '*B08_10m.jp2'`
      gdal_translate -tr 20 20 -r 'average' \$B08 B08_20m.tif
      """

}

workflow {
    // Define the input name
    //def name = 'World'
    s2_files = Channel.fromPath(params.input.s2) // Read the configuration file

    // Call the process with the input
    s2 = unzip(s2_files) // Call the process with parameters from the hello.config file
    translate_blue(s2)
    translate_green(s2)
    translate_red(s2)
    translate_nir(s2)
}