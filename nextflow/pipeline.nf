#!usr/bin/env nextflow


process unzip {

    input:
        path zipfile

    output:
        path '*.SAFE'

    script:
    """
    unzip '$zipfile'
    """

}


process translate_blue {

    input:
        path safe

    output:
        path 'blue.tif'

    script:
    """
    BLUE=find -L '$safe' -name '*B02_10m.jp2'
    gdal_translate -tr 20 20 -r 'average' \$BLUE blue.tif
    """

} 

process translate_green {

    input:
        path safe

    output:
        path 'green.tif'

    script:
    """
    GREEN=find -L '$safe' -name '*B03_10m.jp2'
    gdal_translate -tr 20 20 -r 'average' \$GREEN green.tif
    """

} 

process translate_red {

    input:
        path safe

    output:
        path 'red.tif'

    script:
    """
    RED=find -L '$safe' -name '*B04_10m.jp2'
    gdal_translate -tr 20 20 -r 'average' \$RED red.tif
    """

} 

process translate_nir {

    input:
        path safe

    output:
        path 'nir.tif'

    script:
    """
    NIR=find -L '$safe' -name '*B08_10m.jp2'
    gdal_translate -tr 20 20 -r 'average' \$NIR nir.tif
    """

} 


workflow {

    s2_files = Channel.fromPath(params.input.s2)

    s2 = unzip(s2_files) 
    translate_blue(s2)
    translate_green(s2)
    translate_red(s2)
    translate_nir(s2)
    
}