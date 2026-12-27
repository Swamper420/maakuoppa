#!/usr/bin/env bash
# CC0 sources for build_textures.py.   fetch.sh <empty dir>
mkdir -p "$1"; cd "$1" || exit 1
for n in snow_02 snow_03 forest_ground_04 forest_leaves_03 snow_floor; do for m in disp nor_gl diff rough; do
  curl -sfO "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/$n/${n}_${m}_1k.jpg" && mv "${n}_${m}_1k.jpg" "${n}_$m.jpg"; done; done
for n in Snow006 Snow014 Moss002 Ice003; do mkdir -p $n; curl -sfL -o $n.zip "https://ambientcg.com/get?file=${n}_1K-JPG.zip" && unzip -qo $n.zip -d $n; done
for n in snow_field_2_puresky kloppenheim_07_puresky; do curl -sfO "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/2k/${n}_2k.hdr"; done
