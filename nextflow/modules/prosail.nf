#!/usr/bin/env nextflow

/*
 * This module entails all processes for the Radiative Transfer Modelling
 * with ProSail:
 *  - generate_parameters
 *  - split_parameters
 *  - simulate_rtm
 *  - resample_simulation
 *  - merge_simulations
 *  - invert_rtm
 */

process generate_parameters {
    // generates n random parameter combinations for ProSail Look-up Table
    label 'prosail'
    
    output:
        path 'parameters.csv'

    script:
    """
    createRandomParameters.py \\
        --parameterFile parameters.csv \\
        --LUTsize $params.rtm.number \\
        --minN $params.rtm.minN --maxN $params.rtm.maxN \\
        --minCab $params.rtm.minCab --maxCab $params.rtm.maxCab \\
        --minCbrown $params.rtm.minCbrown --maxCbrown $params.rtm.maxCbrown \\
        --minCw $params.rtm.minCw --maxCw $params.rtm.maxCw \\
        --minCm $params.rtm.minCm --maxCm $params.rtm.maxCm \\
        --minLAI $params.rtm.minLAI --maxLAI $params.rtm.maxLAI
    """
}

process split_parameters {
    // splits Look-Up Table into chunks
    input:
        path para

    output:
        path 'parameters-split_*'

    script:
    """
    split -l $params.rtm.chunk $para parameters-split_ \\
        --numeric-suffixes=1 \\
        --suffix-length=5
    """
}

process simulate_rtm {

    label 'prosail'

    input:
        path lut

    output:
        path "${lut}-simulation.csv"

    script:
    """
    createLUT.py \\
        --parameterFile ${lut} \\
        --LUTFile ${lut}-simulation.csv
    """
}

process resample_simulation {

    label 'prosail'

    input:
        tuple path(simulation), path(spectral_response)

    output:
        path "${simulation}-resampled.csv"

    script:
    """
    resampleLUT.py \\
        --LUTFile ${simulation} \\
        --SRFFile ${spectral_response} \\
        --resLUTFile ${simulation}-resampled.csv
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

    label 'binary'

    input:
        tuple path(simulation), path(parameters), path(composite), val(tile)

    output:
        tuple path("${tile}-inversion.tif"), val(tile)

    script:
    """
    rtm-inversion \\
        -s ${simulation} \\
        -l ${parameters} \\
        -i ${composite} \\
        -o ${tile}-inversion.tif \\
        -a 50 \\
        -n 200 
    """
}

/*
 * Notes:
 * - Stats: histogram of the prosail parameters -> image statistics -> gdalinfo + python plotting
 * - Cloud mask: gdal_calc.py usage as needed
 */
