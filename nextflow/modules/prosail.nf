process generate_parameters {
    output:
        path 'parameters.csv'

    script:
    """
    createRandomParameters.py --parameterFile parameters.csv --LUTsize $params.rtm.number \
    --minN      $params.rtm.minN      --maxN  $params.rtm.maxN \
    --minCab    $params.rtm.minCab    --maxCab   $params.rtm.maxCab \
    --minCbrown $params.rtm.minCbrown --maxCbrown $params.rtm.maxCbrown \
    --minCw     $params.rtm.minCw     --maxCw     $params.rtm.maxCw \
    --minCm     $params.rtm.minCm     --maxCm     $params.rtm.maxCm \
    --minLAI    $params.rtm.minLAI    --maxLAI   $params.rtm.maxLAI \
    """
}


process split_parameters {
    input:
        path para

    output:
        path 'parameters-split_*'

    script:
    """
    split -l $params.rtm.chunk $para parameters-split_ --numeric-suffixes=1 --suffix-length=5
    """
}


process simulate_rtm {
    input:
        path lut

    output:
        path "${lut}-simulation.csv"

    script:
    """
     createLUT.py --parameterFile ${lut} --LUTFile ${lut}-simulation.csv
    """
}

process resample_simulation {
    input:
        tuple path(simulation), path(spectral_response)

    output:
        path "${simulation}-resampled.csv"

    script:
    """
    resampleLUT.py --LUTFile ${simulation} --SRFFile ${spectral_response} --resLUTFile ${simulation}-resampled.csv
    """
}

process merge_simulations {
    input:
        path simulations

    output:
        path "simulation.csv"

    script:
    """
    cat *.csv > simulation.csv
    """
}

process invert_rtm {
    input:
        tuple path(simulation), path(parameters), path(composite), val(tile)

    output:
        tuple path("${tile}-inversion.tif"), val(tile)

    publishDir "output/inversion", mode: 'copy'

    script:
    """
    rtm-inversion -s ${simulation} -l ${parameters} -i ${composite} -o ${tile}-inversion.tif -a 100 -n 100
    """
}

/*  stats: histogram of the prosail parameters -> image statistics -> gdalinfo + python plot/figure
    cloud Mask: gdal_calc and use 

*/