#!/usr/bin/env nextflow

/*
 * ProSail Processing Pipeline
 * This Nextflow pipeline performs the following:
 * - Generates random parameters for the RTM (Radiative Transfer Model)
 * - Splits parameters into manageable chunks
 * - Simulates RTM outputs based on the generated parameters
 * - Resamples the simulated outputs to match spectral response functions
 * - Merges all simulated outputs into a single file
 * - Inverts the RTM using the simulated outputs and parameters to produce an inversion result
 */

//////////////////////////////////////////////////
// PROCESS DEFINITIONS
//////////////////////////////////////////////////

// Generate random parameters for the RTM
// This process creates a CSV file with random parameters based on the specified ranges
process generate_parameters {

    label 'prosail'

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

// Split the generated parameters into smaller chunks for parallel processing
// This process uses the `split` command to divide the parameters file into smaller files
// based on the specified number of lines per chunk
// The chunk size is defined by the `rtm.chunk` parameter
// Each output file is named with a numeric suffix for easy identification
// Example: parameters-split_00001, parameters-split_00002, etc.
// The `--numeric-suffixes=1` option ensures that the suffix starts from 1
// The `--suffix-length=5` option ensures that the suffix is always 5 digits long
// This is useful for maintaining a consistent naming convention across multiple chunks
// The input is a path to the parameters file generated in the previous step
// The output is a series of files named 'parameters-split_XXXXX' where XXXXX is a numeric suffix
// The `split` command is used to divide the file into smaller parts,
// each containing a specified number of lines defined by the `rtm.chunk` parameter
// The `-l` option specifies the number of lines per output file
// The `--numeric-suffixes=1` option ensures that the suffix starts from 1
// The `--suffix-length=5` option ensures that the suffix is always 5 digits long
// This is useful for maintaining a consistent naming convention across multiple chunks
// The output files are named 'parameters-split_XXXXX' where XXXXX is a numeric suffix
// The input is a path to the parameters file generated in the previous step
// The output is a series of files named 'parameters-split_XXXXX' where XXXXX is a numeric suffix
// The `split` command is used to divide the file into smaller parts,       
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

// Simulate RTM outputs based on the generated parameters
// This process takes each split parameters file and generates a simulation output
// The output is a CSV file containing the simulated data
// The input is a path to the split parameters file
// The output is a path to the simulation CSV file, named with the original parameters file name
// The `createLUT.py` script is used to generate the simulation based on the parameters
// The `--parameterFile` option specifies the input parameters file
// The `--LUTFile` option specifies the output file for the simulation results
process simulate_rtm {

    label 'prosail'

    input:
        path lut

    output:
        path "${lut}-simulation.csv"

    script:
    """
     createLUT.py --parameterFile ${lut} --LUTFile ${lut}-simulation.csv
    """

}

// Resample the simulated outputs to match spectral response functions
// This process takes the simulation output and a spectral response function file
// It uses the `resampleLUT.py` script to resample the simulation data
// The output is a resampled CSV file named with the original simulation file name
// The input is a tuple containing the path to the simulation file and the spectral response file
// The output is a path to the resampled CSV file, named with the original simulation file name
// The `resampleLUT.py` script is used to resample the simulation data
// The `--LUTFile` option specifies the input simulation file
// The `--SRFFile` option specifies the spectral response function file
// The `--resLUTFile` option specifies the output file for the resampled data
// The resampling process adjusts the spectral resolution of the simulation data
// to match the spectral response function, allowing for better comparison with real-world data
// The output file is named with the original simulation file name, suffixed with '-resampled.csv'
// This ensures that the resampled data is easily identifiable and traceable back to the original simulation
process resample_simulation {

    label 'prosail'

    input:
        tuple path(simulation), path(spectral_response)

    output:
        path "${simulation}-resampled.csv"

    script:
    """
    resampleLUT.py --LUTFile ${simulation} --SRFFile ${spectral_response} --resLUTFile ${simulation}-resampled.csv
    """
}

// Merge all simulated outputs into a single CSV file
// This process concatenates all the resampled simulation files into one file
// The output is a single CSV file named 'simulation.csv'
// The input is a path to the directory containing the resampled simulation files
// The output is a path to the merged CSV file named 'simulation.csv'
// The `cat` command is used to concatenate all CSV files in the current directory
// The output file is named 'simulation.csv' to provide a unified view of all simulations
// This allows for easier analysis and processing of the combined simulation data
// The merged file contains all the resampled simulation data, making it easier to work with in
// subsequent steps of the pipeline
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
    rtm-inversion -l ${parameters} -s ${simulation} -i ${composite} -o ${tile}-inversion.tif
    """
}
