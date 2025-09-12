#!/usr/bin/env nextflow

/////////////////////////////////
// PROSAIL Processing Pipeline //
/////////////////////////////////

/*
 * ================================
 * # PROCESS DEFINITIONS OVERVIEW #
 * ================================
 *
 * Each process in this PROSAIL Nextflow pipeline encapsulates a specific 
 * preprocessing or analysis task using the python PROSAIL package.
 *
 * - generate_parameters
 *   Generates a CSV of random RTM input parameters based on specified bounds.
 *
 * - split_parameters
 *   Splits the full parameter set into smaller chunks for parallel simulation.
 *
 * - simulate_rtm
 *   Runs forward PROSAIL RTM simulations for each parameter chunk.
 *
 * - resample_simulation
 *   Resamples simulated spectra using spectral response functions (SRFs).
 *
 * - merge_simulations
 *   Concatenates all resampled simulations into a single LUT file.
 *
 * - invert_rtm
 *   Inverts RTM to estimate parameters from spectral composites and LUT.
 */

/////////////////////////
// PROCESS DEFINITIONS //
/////////////////////////

// ================================================
// GENERATE_PARAMETERS: Create random RTM inputs
// ------------------------------------------------
// Generates a CSV file of randomly sampled PROSAIL input parameters,
// using min/max values defined in pipeline parameters.
// This serves as the base LUT for forward simulation.
// ================================================
process generate_parameters {

    label 'prosail'

    output:
        path 'parameters.csv'

    script:
    """
    createRandomParameters.py           \
    --parameterFile parameters.csv      \
    --LUTsize   $params.rtm.number      \
    --minN      $params.rtm.minN        \
    --maxN      $params.rtm.maxN        \
    --minCab    $params.rtm.minCab      \
    --maxCab    $params.rtm.maxCab      \
    --minCbrown $params.rtm.minCbrown   \
    --maxCbrown $params.rtm.maxCbrown   \
    --minCw     $params.rtm.minCw       \
    --maxCw     $params.rtm.maxCw       \
    --minCm     $params.rtm.minCm       \
    --maxCm     $params.rtm.maxCm       \
    --minLAI    $params.rtm.minLAI      \
    --maxLAI    $params.rtm.maxLAI
    """
}

// ================================================
// SPLIT_PARAMETERS: Divide LUT into smaller files
// ------------------------------------------------
// Splits the full parameters file into smaller chunks, each containing
// a fixed number of lines defined by `params.rtm.chunk`. This enables
// parallel simulation in the next step.
// ================================================
process split_parameters {

    input:
        path para

    output:
        path 'parameters-split_*'

    script:
    """
    split                                            \
        -l $params.rtm.chunk $para parameters-split_ \
        --numeric-suffixes=1 --suffix-length=5
    """

}

// ================================================
// SIMULATE_RTM: Run forward PROSAIL model
// ------------------------------------------------
// Performs forward simulations of canopy reflectance using PROSAIL.
// Each chunk of parameters produces its own simulation output as CSV.
// ================================================
process simulate_rtm {

    label 'prosail'

    input:
        path lut

    output:
        path "${lut}-simulation.csv"

    script:
    """
     createLUT.py                           \
        --parameterFile ${lut}              \
        --LUTFile ${lut}-simulation.csv
    """

}

// ==========================================================
// RESAMPLE_SIMULATION: Match output to spectral response
// ----------------------------------------------------------
// Resamples simulated spectra to match a given spectral response
// function (e.g., sensor-specific bands). Prepares simulations
// for comparison with observed reflectance data.
// ==========================================================
process resample_simulation {

    label 'prosail'

    input:
        tuple path(simulation), path(spectral_response)

    output:
        path "${simulation}-resampled.csv"

    script:
    """
    resampleLUT.py                                  \
        --LUTFile ${simulation}                     \
        --SRFFile ${spectral_response}              \
        --resLUTFile ${simulation}-resampled.csv    
    """
}

// ================================================
// MERGE_SIMULATIONS: Combine all LUTs
// ------------------------------------------------
// Merges all resampled simulation files into a single CSV.
// This becomes the master LUT for inversion.
// ================================================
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

// ==================================================
// INVERT_RTM: Perform RTM inversion on composites
// --------------------------------------------------
// Uses the simulation LUT and parameters to invert observed
// composite reflectance data and estimate vegetation parameters.
// Each tile produces its own inversion result as GeoTIFF.
// ==================================================
process invert_rtm {

    label 'binary'

    input:
        tuple path(simulation), path(parameters), path(composite), val(tile)

    output:
        tuple path("${tile}-inversion.tif"), val(tile)

    script:
    """
    rtm-inversion \
        -l ${parameters} \
        -s ${simulation} \
        -i ${composite} \
        -o ${tile}-inversion.tif \
        -a 0.5 \
        -n 5000
    """
}
