#!/usr/bin/bash

# unzip $1 -d $2

B02=$(find $2 -name '*B02_10m.jp2')
B03=$(find $2 -name '*B03_10m.jp2')
B04=$(find $2 -name '*B04_10m.jp2')
B05=$(find $2 -name '*B05_20m.jp2')
B06=$(find $2 -name '*B06_20m.jp2')
B07=$(find $2 -name '*B07_20m.jp2')
B08=$(find $2 -name '*B08_10m.jp2')
B8A=$(find $2 -name '*B8A_20m.jp2')
B11=$(find $2 -name '*B11_20m.jp2')
B12=$(find $2 -name '*B12_20m.jp2')


# echo $(basename "$B02")
# echo $(basename "$B03")
# echo $(basename "$B04")
# echo $(basename "$B05")
# echo $(basename "$B06")
# echo $(basename "$B07")
# echo $(basename "$B08")
# echo $(basename "$B8A")
# echo $(basename "$B11")
# echo $(basename "$B12")

# create tmp directory
mkdir -p tmp

echo "Resampling 10m bands to 20m..."
gdal_translate -tr 20 20 -r 'average' $B02 tmp/BO2_20m.tif
gdal_translate -tr 20 20 -r 'average' $B03 tmp/BO3_20m.tif
gdal_translate -tr 20 20 -r 'average' $B04 tmp/BO4_20m.tif
gdal_translate -tr 20 20 -r 'average' $B08 tmp/BO8_20m.tif

mkdir -p layerstacks

echo "Creating layerstack..."
gdal_merge.py -o layerstacks/layerstack.tif -seperate -co INTERLEAVE=BAND \
    tmp/BO2_20m.tif \
    tmp/BO3_20m.tif \
    tmp/BO4_20m.tif \
    $B05 \
    $B06 \
    $B07 \
    tmp/BO8_20m.tif \
    $B8A \
    $B11 \
    $B12

# remove tmp files
rm -r tmp


echo "Rescaling reflectance..."
gdal_calc.py --calc 'A-1000' -A layerstacks/layerstack.tif --outfile layerstacks/rescaled.tif --allBands A --type Int16 --overwrite


echo "Calculating NDVI..."
mkdir -p ndvi
gdal_calc.py -A layerstacks/rescaled.tif -B layerstacks/rescaled.tif --A_band 8 --B_band 3 --calc '(A-B)/(A+B)*10000' --outfile ndvi/ndvi.tif --overwrite
