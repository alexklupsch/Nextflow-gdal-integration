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

process mask_ndvi {
    input:
        tuple path(ndvi), val(ID)

    output:
        tuple path('ndvi_masked.tif'), val(ID)

    script:
    """
    gdal_calc.py -A ${ndvi} --calc 'A*(A>3000)' --outfile ndvi_masked.tif
    """
}

process layerstack {
    input:
        tuple path(allfiles), val(ID)

    output:
        tuple path("${ID}-lstack.tif"), val(ID)

    script:
    """
    gdal_merge.py -o ${ID}-lstack.tif -separate -co INTERLEAVE=BAND \
    blue* green* red* re1* re2* re3* nir1* nir2* swir1* swir2* ndvi_masked*
    """
}

process composite {

    input:
        tuple path(allfiles), val(ID), val(tile)

    output:
        tuple path("${tile}-composite.tif"), val(tile)

    script:
    """
    max-ndvi *.tif -o ${tile}-composite.tif
    """
}

process mosaic {

    publishDir "$params.output", mode: 'copy'

    input:
        tuple path(alltiles), val(name)

    output:
        tuple path("${name}-mosaic.tif"), val(name)

    script:
    """
    gdal_merge.py -o ${name}-mosaic.tif -co INTERLEAVE=BAND *.tif
    """

}
