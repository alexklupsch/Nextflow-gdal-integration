#!/usr/bin/env Rscript

# Get command line arguments (skip the first one — the script name)
args <- commandArgs(trailingOnly = TRUE)

# Parse arguments
input_file <- args[1]
output_dir <- args[2]

# Print for debugging
cat("Input file:", input_file, "\n")
cat("Output directory:", output_dir, "\n")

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
  position = tm_pos_out("center", "bottom", pos.h = "center", pos.v = "TOP"))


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

################
## Difference ##
################

difference <- rast(input_file)
names(difference) <- c("N", "cab [ug/cm²]", "cbrown", "caw [cm]", "cm [g/cm²]", "lidfa", "lai")

# N
N <-
  tm_shape(difference$N) +
  tm_raster(
    col.scale = tm_scale_intervals(n = 5, values = "brewer.rd_yl_gn"),
    col.legend = legend
  ) +
  tm_basemap("CartoDB.PositronNoLabels") +
  tm_graticules(n.x = 3, n.y = 2) +
  layout(label = "Leaf Structure Parameter")

# cab
cab <-
  tm_shape(difference$`cab [ug/cm²]`) +
  tm_raster(
    col.scale = tm_scale_intervals(n = 5, values = "brewer.rd_yl_gn"),
    col.legend = legend
  ) +
  tm_basemap("CartoDB.PositronNoLabels") +
  tm_graticules(n.x = 3, n.y = 2) +
  layout(label = "Chlorophyll a + b Concentration")

# cbrown
cbrown <-
  tm_shape(difference$cbrown) +
  tm_raster(
    col.scale = tm_scale_intervals(n = 5, values = "brewer.rd_yl_gn"),
    col.legend = legend
  ) +
  tm_basemap("CartoDB.PositronNoLabels") +
  tm_graticules(n.x = 3, n.y = 2) +
  layout(label = "Brown Pigment")

# caw
caw <-
  tm_shape(difference$`caw [cm]`) +
  tm_raster(
    col.scale = tm_scale_intervals(n = 5, values = "brewer.rd_yl_gn"),
    col.legend = legend
  ) +
  tm_basemap("CartoDB.PositronNoLabels") +
  tm_graticules(n.x = 3, n.y = 2) +
  layout(label = "Equivalent Water Thickiness")

# cm
cm <-
  tm_shape(difference$`cm [g/cm²]`) +
  tm_raster(
    col.scale = tm_scale_intervals(n = 5, values = "brewer.rd_yl_gn"),
    col.legend = legend
  ) +
  tm_basemap("CartoDB.PositronNoLabels") +
  tm_graticules(n.x = 3, n.y = 2) +
  layout(label = "Dry Matter Content")

# lidfa
lidfa <-
  tm_shape(difference$lidfa) +
  tm_raster(
    col.scale = tm_scale_intervals(n = 5, values = "brewer.rd_yl_gn"),
    col.legend = legend
  ) +
  tm_basemap("CartoDB.PositronNoLabels") +
  tm_graticules(n.x = 3, n.y = 2) +
  layout(label = "Leaf Angle Distribution")

# lai
lai <-
  tm_shape(difference$lai) +
  tm_raster(
    col.scale = tm_scale_intervals(n = 5, values = "brewer.rd_yl_gn"),
    col.legend = legend
  ) +
  tm_basemap("CartoDB.PositronNoLabels") +
  tm_graticules(n.x = 3, n.y = 2) +
  layout(label = "Leaf Area Index")


difference_map <- tmap_arrange(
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
  difference_map,       # your tmap object
  filename = paste0(output_dir, "/difference-map.pdf"),
  width = 297,          # A4 width in inches (landscape)
  height = 210,         # A4 height in inches (landscape)
  units = "mm"
)

make_titled_pdf(
  title = "PROSAIL Inversion Difference (2018 vs. 2024)",
  input_file = paste0(output_dir, "/difference-map.pdf"),
  output_dir = output_dir,
  output_file = "difference-map.pdf"
)
