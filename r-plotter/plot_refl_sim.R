#!/usr/bin/env Rscript

# Get command line arguments (skip the first one — the script name)
args <- commandArgs(trailingOnly = TRUE)

# Parse arguments
input_file <- args[1]
output_dir <- args[2]
type <- args[3]
year <- args[4]

# Print for debugging
cat("Input file:", input_file, "\n")
cat("Output directory:", output_dir, "\n")
cat("Type:", type, "\n")

require("terra")
require("geodata")
require("tmap")


layout <- function(label) {
                    return(tm_layout(
                                inner.margins = c(0.01, 0.01, 0.01, 0.01), # top, right, bottom, left
                                panel.labels = c(label),
                                panel.label.size = 0.7,
                                panel.label.frame.r = 0,
                                frame.r = 0
                          )
                )
}

legend <- tm_legend(
              orientation = "landscape",
              frame.r = 0,
              width = 20,
              height = 3.5,
              position = tm_pos_out("center", "bottom", pos.h = "center", pos.v = "top"))


make_titled_pdf <- function(title, input_file, output_dir, output_file) {
  tex_file <- paste0(output_dir, "/temp.tex")
  
  
  tex <- sprintf('
    \\documentclass{article}
    \\usepackage[margin=0.8in]{geometry}
    \\usepackage{pdfpages}
    \\usepackage{titling}
    \\usepackage{pdflscape} %% for landscape pages
    \\setlength{\\parindent}{0pt}
    \\begin{document}
    
    \\begin{landscape}
      %% Title + included PDF in true landscape
      \\includepdf[
          pages=-,
          landscape,           %% make the output page landscape
          turn=false,          %% dont auto-rotate based on PDF flags
          scale=0.95,
          pagecommand={
            \\thispagestyle{empty}  %% remove page number
            \\vspace*{-5em}%%
            {\\sffamily\\LARGE\\bfseries %s}\\\\
          },
          offset=0 0
      ]{%s}
    \\end{landscape}    
    
    \\end{document}
  ', title, input_file)
  
  writeLines(tex, tex_file)
  tinytex::latexmk(tex_file)                 # compiles to wrap_pdf_with_title.pdf
  file.rename(paste0(output_dir, "/temp.pdf"), paste0(output_dir, "/", output_file))
  file.remove(paste0(output_dir, "/temp.tex"))  # Clean up temporary file
}

#################
## Reflectance ##
#################
if (type == "reflectance") {
  reflectance <- rast(input_file)
  names(reflectance) <- c("B02", "B03", "B04", "B05", "B06", "B07", "B08", "B8A", "B11", "B12")
  
  # Band 02
  band_02 <-
    tm_shape(reflectance$B02) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Blue (cw = 490nm, bw = 65nm)")
  
  # Band 03
  band_03 <-
    tm_shape(reflectance$B03) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Green (cw = 560nm, bw = 35nm)")
  
  # Band 04
  band_04 <-
    tm_shape(reflectance$B04) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Red (cw = 665nm, bw = 30nm)")
  
  # Band 05
  band_05 <-
    tm_shape(reflectance$B05) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Red Edge (cw = 705nm, bw = 15nm)")
  
  # Band 06
  band_06 <-
    tm_shape(reflectance$B06) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Red Edge (cw = 740nm, bw = 15nm)")
  
  # Band 07
  band_07 <-
    tm_shape(reflectance$B07) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Red Edge (cw = 783nm, bw = 20nm)")
  
  # Band 08
  band_08 <-
    tm_shape(reflectance$B08) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "NIR (cw = 842nm, bw = 115nm)")
  
  # Band 8A
  band_8A <-
    tm_shape(reflectance$B8A) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "NIR (cw = 865nm, bw = 20nm)")
  
  
  # Band 11
  band_11 <-
    tm_shape(reflectance$B11) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "SWIR (cw = 1610nm, bw = 90nm)")
  
  # Band 12
  band_12 <-
    tm_shape(reflectance$B12) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "SWIR (cw = 2190nm, bw = 180nm)")
  
  reflectance_map <- tmap_arrange(
    band_02,
    band_03,
    band_04,
    band_05,
    band_06,
    band_07,
    band_08,
    band_8A,
    band_11,
    band_12,
    ncol = 4,
    nrow = 3
  )
  
  tmap_save(
    reflectance_map,      # your tmap object
    filename = paste0(output_dir, "/reflectance-map.pdf"),
    width = 297,          # A4 width in inches (landscape)
    height = 210,         # A4 height in inches (landscape)
    units = "mm"
  )

  make_titled_pdf(
    title = paste("Sentinel-2 Reflectance Bands", year),
    input_file = paste0(output_dir, "/reflectance-map.pdf"),
    output_dir = output_dir,
    output_file = "reflectance-map.pdf"
  )
}


################
## Simulation ##
################
if (type == "simulation") {
  
  simulation <- rast(input_file)
  names(simulation) <- c("N", "cab [ug/cm²]", "cbrown", "caw [cm]", "cm [g/cm²]", "lidfa", "lai")
  
  # N
  N <-
    tm_shape(simulation$N) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Leaf Structure Parameter")
  
  # cab
  cab <-
    tm_shape(simulation$`cab [ug/cm²]`) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Chlorophyll a + b Concentration")
  
  # cbrown
  cbrown <-
    tm_shape(simulation$cbrown) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Brown Pigment")
  
  # caw
  caw <-
    tm_shape(simulation$`caw [cm]`) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Equivalent Water Thickiness")
  
  # cm
  cm <-
    tm_shape(simulation$`cm [g/cm²]`) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Dry Matter Content")
  
  # lidfa
  lidfa <-
    tm_shape(simulation$lidfa) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Leaf Angle Distribution")
  
  # lai
  lai <-
    tm_shape(simulation$lai) +
    tm_raster(
      col.scale = tm_scale_continuous(values = "viridis"),
      col.legend = legend
    ) +
    tm_basemap("CartoDB.PositronNoLabels") +
    tm_graticules(n.x = 3, n.y = 2) +
    layout(label = "Leaf Area Index")
  
  
  simulation_map <- tmap_arrange(
    N,
    cab,
    cbrown,
    caw,
    cm,
    lidfa,
    lai,
    ncol = 3,
    nrow = 3
  )
  
  tmap_save(
    simulation_map,       # your tmap object
    filename = paste0(output_dir, "/simulation-map.pdf"),
    width = 297,          # A4 width in inches (landscape)
    height = 210,         # A4 height in inches (landscape)
    units = "mm"
  )

  make_titled_pdf(
    title = paste("PROSAIL Refletance Band Inversion", year),
    input_file = paste0(output_dir, "/simulation-map.pdf"),
    output_dir = output_dir,
    output_file = "simulation-map.pdf"
  )
}