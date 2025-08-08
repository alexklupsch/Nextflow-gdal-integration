workflow calc_difference_parallel {
    take:
    input_ch // [type, file_2018, file_2024]
    
    main:
    // Create a channel with band numbers
    input_ch
        | map { type, file_2018, file_2024 ->
            // Create tuples for each band (assuming 7 bands)
            (1..7).collect { band ->
                [type, file_2018, file_2024, band]
            }
        }
        | flatten()
        | collate(4) // Group back into tuples of 4
        | calc_difference_single_band
        | groupTuple(by: [0]) // Group by type
        | merge_bands
        
    emit:
    merge_bands.out
}

process calc_difference_single_band {
    input:
    tuple val(type), path(belgium_2018, stageAs: "input_2018.tif"), path(belgium_2024, stageAs: "input_2024.tif"), val(band)
    
    output:
    tuple val(type), path("difference_band_${band}.tif"), val(band)
    
    script:
    """
    gdal_calc.py \
        --calc="((B!=-9999)*(A!=-9999))*(B-A) + ((A==-9999)+(B==-9999))*(-9999)" \
        -A "input_2018.tif" --A_band=${band} \
        -B "input_2024.tif" --B_band=${band} \
        --co COMPRESS=ZSTD \
        --type=Float32 \
        --NoDataValue=-9999 \
        --outfile="difference_band_${band}.tif"
    """
}

process merge_bands {
    publishDir "${params.output.difference}", mode: 'copy'
    
    input:
    tuple val(type), path(band_files), val(bands)
    
    output:
    path("difference_2018_2024.tif")
    
    script:
    def sorted_files = band_files.sort { a, b -> 
        a.name.tokenize('_')[-1].tokenize('.')[0] as Integer <=> 
        b.name.tokenize('_')[-1].tokenize('.')[0] as Integer 
    }
    """
    gdal_merge.py -separate -a_nodata -9999 -o "difference_2018_2024.tif" ${sorted_files.join(' ')}
    """
}

// ===============================================
// MAPS: Generate visualizations of processed data
// -----------------------------------------------
// Creates PDF maps of the difference using R scripts.
// Useful for visual inspection and reporting of results.
// ===============================================
process generate_maps {
    
    cache 'false'

    label 'rplotter'

    publishDir "${params.output.difference}", mode: 'copy'

    input:
        path(input_file)

    output:
        path("*.pdf")

    script:
    """
    Rscript /scripts/plot_diff.R "${input_file}" .
    """
}

