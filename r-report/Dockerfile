# Use the geospatial base image with system dependencies
FROM rocker/geospatial:latest

# Install required R packages
RUN R -e "install.packages(c('terra', 'geodata', 'tmap', 'jsonlite', 'dplyr', 'tibble',  'tidyr', 'purrr', 'stringr', 'gt', 'reactable', 'reactablefmtr', 'ggplot2', 'scales', 'sf', 'leaflet', 'RColorBrewer', 'viridisLite'), dependencies=TRUE)"

RUN mkdir -p /.cache/quarto && chmod -R 777 /.cache
# # Install Quarto CLI
# RUN apt-get update && apt-get install -y wget \
#     && wget https://quarto.org/download/latest/quarto-linux-amd64.deb \
#     && apt-get install -y ./quarto-linux-amd64.deb \
#     && rm quarto-linux-amd64.deb \
#     && apt-get clean \
#     && rm -rf /var/lib/apt/lists/*

# Set Quarto cache dir to a writable location
ENV QUARTO_CACHE_DIR=/tmp/quarto

# Create the cache directory now (avoids first-run race)
RUN mkdir -p /tmp/quarto && chmod -R 777 /tmp/quarto

# Create a writable /report dir
RUN mkdir -p /report

# Copy the QMD into /report
COPY report_refl_sim.qmd /report/refl_sim/report.qmd
COPY report_diff.qmd /report/diff/report.qmd


# Make /report and its contents writable for all users
RUN chmod -R 777 /report

WORKDIR /report