# Use the geospatial base image with system dependencies
FROM rocker/geospatial:latest

# Install required R packages
RUN R -e "install.packages(c('terra', 'geodata', 'tmap', 'tinytex'), dependencies=TRUE)"

# If tlmgr is available:
RUN tlmgr update --self && \
    tlmgr install pdfpages geometry titling pdflscape latexmk

# Create working directory
WORKDIR /scripts

# Copy all your R scripts into the image
COPY plot_refl_sim.R /scripts/plot_refl_sim.R
COPY plot_diff.R /scripts/plot_diff.R

# Set a flexible entrypoint
CMD ["Rscript"]









