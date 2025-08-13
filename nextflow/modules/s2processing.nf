#!/usr/bin/env nextflow

////////////////////////////////////
// Sentinel-2 Processing Pipeline //
////////////////////////////////////

/*
 * ================================
 * # PROCESS DEFINITIONS OVERVIEW #
 * ================================
 *
 * Each process in this Sentinel-2 Nextflow pipeline encapsulates a specific 
 * image preprocessing or analysis task using GDAL and other tools.
 *
 * Processes:
 *
 * - translate_band
 *   Downsamples 10m bands to 20m resolution using gdal_translate with average resampling.
 *
 * - emit_band
 *   Passes through existing 20m resolution bands by copying them into the working structure.
 *
 * - rescale_band
 *   Rescales the offset by subtracting 1000 from all pixel values.
 *
 * - create_cloud_mask
 *   Generates a binary cloud mask using the Sentinel-2 SCL band, masking cloud and shadow pixels.
 *
 * - mask_clouds
 *   Applies the cloud mask to input bands to remove cloud-covered pixels.
 *
 * - warp
 *   Reprojects and resamples bands to a common spatial reference system using gdalwarp.
 *
 * - calc_ndvi
 *   Computes the NDVI index from the Red (B04) and NIR (B08) bands and scales by 10,000.
 *
 * - mask_ndvi
 *   Filters NDVI output to retain only values above a chosen vegetation threshold of 0.3.
 *
 * - layerstack
 *   Stacks all individual bands and NDVI into a single multi-band GeoTIFF for downstream use.
 *
 * - composite
 *   Aggregates Sentinel-2 bands from multiple recording dates via maximum-NDVI composition.
 *
 * - mosaic
 *   Merges multiple spatial tiles into a single seamless raster and generates overviews.
 *
 * - crop
 *   Crops the mosaic to the Belgium boundary using a provided geopackage.
 * 
 * - set_NoData_parallel
 *   Sets NoData values for each band in the mosaic to -9999.
 * 
 * - merge_bands
 *   Combines individual band files into a single multi-band raster.
 *
 * - generate_maps
 *   Creates PDF maps of the processed data using R scripts for visualization.
 *
 * - generate_stats
 *   Computes statistics for each mosaic via gdalinfo, outputting JSON and text files.
 *
 * - generate_report
 *   Generates an HTML report summarizing properties, extent, data summary, and visualizations for each mosaic.
 */



/////////////////////////
// PROCESS DEFINITIONS //
/////////////////////////

// ====================================================
// TRANSLATE_BAND: Converts 10m bands to 20m resolution
// ----------------------------------------------------
// This process downsamples high-resolution (10m) Sentinel-2 bands to 20m resolution
// using `gdal_translate` with average resampling. Useful for harmonizing resolutions 
// across bands for stacking or analysis.
// ====================================================
process translate_band {

    label 'gdal'

    tag "$band" 

    input:
        tuple path(safe), val(ID), val(band)

    output:
        tuple path("${band}_20m.tif"), val(ID)

    script:
    """
    FILE=\$(find -L '$safe' -name '*${band}_10m.jp2')
    gdal_translate \
        -tr 20 20  \
        -r 'average' \
        -co COMPRESS=ZSTD \
        \$FILE ${band}_20m.tif
    """
}

// =============================================
// EMIT_BAND: Pass-through process for 20m bands
// ---------------------------------------------
// Selects and copies 20m bands. Acts as a bridge to bring
// pre-aligned bands into the workflow.
// =============================================
process emit_band {

    tag "$band"

    input:
        tuple path(safe), val(ID), val(band)

    output:
        tuple path("${band}_20m.tif"), val(ID)

    script:
    """
    FILE=\$(find -L '$safe' -name '*${band}_20m.jp2')
    cp \$FILE ${band}_20m.tif
    """
}

// =====================================
// RESCALE_BAND: Apply offset correction
// -------------------------------------
// Adjusts raw digital numbers by subtracting 1000 from all pixel values.
// This operation rescales the data for further calculations.
// =====================================
process rescale_band {

    label 'gdal'

    input:
        tuple path(singleband), val(ID)

    output:
        tuple path('*-rescaled.tif'), val(ID)

    script:
    """
    gdal_calc.py \
        --calc 'A.astype(numpy.float64)-1000' \
        -A ${singleband} \
        --allBands A \
        --type Int16 \
        --co COMPRESS=ZSTD \
        --outfile ${singleband.baseName}-rescaled.tif
    """
}

// ===============================================
// CREATE_CLOUD_MASK: Generate a binary cloud mask
// -----------------------------------------------
// Creates a cloud mask using Sentinel-2 Scene Classification Layer (SCL).
// Retains only pixels NOT labeled as cloud shadow (3), cloud medium probability (8), or cloud high probability (9).
// Results in a binary mask: 1 = clear, 0 = cloud.
// ===============================================
process create_cloud_mask {
    input: 
        tuple path(safe), val(ID)

    output:
        tuple path("cloud_mask.tif"), val(ID)

    script:
    """
    SCL_FILE=\$(find -L '$safe' -name '*SCL_20m.jp2')
    gdal_calc.py \
        --calc "(A!=3)*(A!=8)*(A!=9)" \
        -A "\$SCL_FILE" \
        --outfile "cloud_mask.tif" \
        --type=Byte
    """
}

// ===================================================
// MASK_CLOUDS: Apply cloud mask to single-band images
// ---------------------------------------------------
// Uses pixel-wise multiplication to mask cloud-covered areas with zeroes.
// The result retains only valid, non-cloud pixels.
// ===================================================
process mask_clouds {
    input:
        tuple path(singleband), path(cloud_mask), val(ID)
    
    output:
        tuple path("*-cloud_masked.tif"), val(ID)

    script:
    """
    gdal_calc.py \
        --calc "A * B" \
        -A "$singleband" \
        -B "$cloud_mask" \
        --type Int16 \
        --co COMPRESS=ZSTD \
        --outfile "${singleband.baseName}-cloud_masked.tif"
    """
}

// ======================================================
// WARP: Project and resample to target coordinate system
// ------------------------------------------------------
// Applies reprojection defined by `params.srs` and resamples 
// the input band via cubic convolution.
// ======================================================
process warp {
    
    label 'gdal'
    
    input:
        tuple path(singleband), val(ID)

    output:
        tuple path('*-warped.tif'), val(ID)

    script:
    """
    gdalwarp \
        -ot Int16 \
        -r cubic \
        -tr 20 20 \
        -t_srs $params.srs \
        -co COMPRESS=ZSTD \
        ${singleband} ${singleband.baseName}-warped.tif
    """
}

// ==================================================================
// CALC_NDVI: Calculate NDVI (Normalized Difference Vegetation Index)
// ------------------------------------------------------------------
// Computes NDVI using Near-Infrared (B08) and Red (B04) bands.
// Output is scaled by 10000 to preserve precision as integer.
// ==================================================================
process calc_ndvi {

    label 'gdal'

    input:
        tuple path(rednirfiles), val(ID)

    output:
        tuple path('ndvi.tif'), val(ID)

    script:
    """
    gdal_calc.py \
        -A B08* \
        -B B04* \
        --calc '(A-B)/(A+B)*10000' \
        --co COMPRESS=ZSTD \
        --outfile ndvi.tif
    """
}

// ================================
// MASK_NDVI: Threshold NDVI values
// --------------------------------
// Filters NDVI raster, keeping only pixels with NDVI above 3000 (i.e., healthy vegetation).
// ================================
process mask_ndvi {

    label 'gdal'

    input:
        tuple path(ndvi), val(ID)

    output:
        tuple path('ndvi_masked.tif'), val(ID)

    script:
    """
    gdal_calc.py \
        --calc 'A*(A>3000)' \
        -A ${ndvi} \
        --co COMPRESS=ZSTD \
        --outfile ndvi_masked.tif
    """
}

// ====================================================================
// LAYERSTACK: Stack all selected bands into a single multi-band raster
// --------------------------------------------------------------------
// Combines spectral bands and NDVI into one GeoTIFF with multiple bands.
// ====================================================================
process layerstack {
    label 'gdal'

    input:
        tuple path(allfiles), val(ID)

    output:
        tuple path("${ID}-layerstack.tif"), val(ID)

    script:
    """
    gdal_merge.py \
        B02* B03* B04* B05* B06* B07* B08* B8A* B11* B12* ndvi_masked* \\
        -separate \
        -co INTERLEAVE=BAND \
        -co COMPRESS=ZSTD \
        -o ${ID}-layerstack.tif
    """
}

// ===========================================
// COMPOSITE: Generate temporal NDVI composite
// -------------------------------------------
// Creates a maximum NDVI composite from multiple Sentinel-2 images.
// ===========================================
process composite {

    label 'binary'

    input:
        tuple path(allfiles), val(ID), val(tile)

    output:
        tuple path("${tile}-composite.tif"), val(tile)

    script:
    """
    max-ndvi \
        *.tif \
        -o ${tile}-composite.tif 
    """
}

// ====================================================
// MOSAIC: Merge spatial tiles into one seamless raster
// ----------------------------------------------------
// Combines multiple adjacent tile composites into a larger unified mosaic.
// Adds internal overviews for faster display in GIS software.
// ====================================================
process mosaic {

    label 'gdal'

    input:
        tuple path(alltiles), val(type)

    output:
        tuple path("${type}-mosaic.tif"), val(type)

    script:
    """
    gdal_merge.py \
        *.tif \
        -co INTERLEAVE=BAND \
        -co BIGTIFF=YES \
        -co COMPRESS=ZSTD \
        -o ${type}-mosaic.tif
    gdaladdo ${type}-mosaic.tif --config COMPRESS_OVERVIEW ZSTD
    """
}

// =====================================
// CROP: Crop mosaic to Belgium boundary
// -------------------------------------
// Crops the mosaic to the specified Belgium boundary.
// The boundary is provided as a geojson.
// =====================================
process crop {
    label 'gdal'

    input:
        tuple path(mosaic), val(type), path(belgium_boundary)

    output:
        tuple path("${type}-mosaic-cropped.tif"), val(type)

    script:
    """
        gdalwarp \
            -cutline ${belgium_boundary} \
            -crop_to_cutline \
            -dstalpha \
            -co BIGTIFF=YES \
            -co COMPRESS=ZSTD \
            -of GTiff \
            ${type}-mosaic.tif \
            ${type}-mosaic-cropped.tif
        gdaladdo ${type}-mosaic-cropped.tif --config COMPRESS_OVERVIEW ZSTD
    """
}


// ==================================================
// SET_NODATA_PARALLEL: Set NoData values for mosaics
// --------------------------------------------------
// Applies a NoData value of -9999 to all pixels in the mosaic bands.
// Uses parallel processing to handle multiple bands efficiently.
// ==========================================================
process set_NoData_parallel {
    input:
        tuple val(type), path(mosaic_band), val(band)
    
    output:
        tuple val(type), path("mosaic_band_${band}.tif"), val(band)
    
    script:
    def gdal_type = 
        type == "reflectance" ? "Int16" :
        type == "simulation"  ? "Float32" :
                                "Float32"  // default fallback

    """
    gdal_calc.py \
        --calc="((A!=0)*(A) + (A==0)*(-9999))" \
        -A "${mosaic_band}" --A_band=${band} \
        --co COMPRESS=ZSTD \
        --type=${gdal_type} \
        --NoDataValue=-9999 \
        --outfile="mosaic_band_${band}.tif"
    """
}

// ==========================================================
// MERGE_BANDS: Combine individual bands into a single mosaic
// ----------------------------------------------------------
// Merges multiple bands into a single multi-band raster.
// ==========================================================
process merge_bands {
    publishDir "${output_dir}", mode: 'copy'
    
    input:
        tuple val(type), path(band_files), val(output_dir)
    
    output:
        tuple path("${type}-mosaic.tif"), val(type), val(output_dir)
    
    script:
    def sorted_files = band_files.sort { a, b -> 
        a.name.tokenize('_')[-1].tokenize('.')[0] as Integer <=> 
        b.name.tokenize('_')[-1].tokenize('.')[0] as Integer 
    }
    """
    gdal_merge.py -separate -a_nodata -9999 -o "${type}-mosaic.tif" ${sorted_files.join(' ')}
    """
}

// ===============================================
// MAPS: Generate visualizations of processed data
// -----------------------------------------------
// Creates PDF maps of the final mosaics using an R script.
// ===============================================
process generate_maps {
    
    // cache 'false'

    label 'plotter'

    publishDir "${output_dir}", mode: 'copy'

    input:
        tuple path(input_file), val(type), val(output_dir), val(year)

    output:
        tuple path("*.pdf"), val(type), val(output_dir), val(year)

    script:
    """
    Rscript /scripts/plot_refl_sim.R ${input_file} . ${type} ${year}
    """
}

// =======================================
// STATS: Generate statistics for a mosaic
// ---------------------------------------
// Computes statistics (min, max, mean, stddev, hist) for each mosaic raster.
// Outputs JSON and TXT files with stats for each band.
// =======================================
process generate_stats {
    
    label 'gdal'

    publishDir "${output_dir}", mode: 'copy'

    input:
        tuple path(mosaic), val(type), val(output_dir), val(year)

    output:
        tuple path(mosaic), path("${type}-stats.json"), path("${type}-stats.txt"), val(type), val(year), val(output_dir)

    script:
    """
    gdalinfo    \
        -stats  \
        -hist   \
        -json ${mosaic} > ${type}-stats.json 
    gdalinfo    \
        -stats  \
        -hist   \
        ${mosaic} > ${type}-stats.txt
    """
}

// =========================================
// REPORT: Generate HTML report for a mosaic
// -----------------------------------------
// Generates an HTML report summarizing properties, extent, 
// data summary, and visualizations for each mosaic.
// ===============================================
process generate_report {
    
    cache 'false'

    label 'report'

    publishDir "${output_dir}/reports/${type}", mode: 'copy'

    input:
        tuple path(mosaic), path(stats_json), path(stats_txt), val(type), val(year), val(output_dir)

    output:
        tuple path("report.html"), path("report_files"), val(type), val(year)

    script:
    def subtitle = 
        type == "reflectance" ? "Sentinel-2 max-NDVI Reflectance Mosaic Composite" :
        type == "simulation"  ? "PROSAIL Simulation Mosaic" :
                                null  // default fallback

    def description = 
        type == "reflectance" ? "Report for the Sentinel-2 reflectance image calculated for the year ${year}." :
        type == "simulation"  ? "Report for the PROSAIL simulation image calculated for the year ${year}." :
                                null  // default fallback

    """
    set -euo pipefail

    # Render a local copy so code executes in the NF work dir
    cp /report/refl_sim/report.qmd ./report.qmd

    quarto render ./report.qmd \
        --metadata subtitle="${subtitle}" \
        --metadata description="${description}" \
        -P input_raster:"${mosaic}" \
        -P input_stats:"${stats_json}" \
        -P type:"${type}" \
        -P year:${year}
    """
}
