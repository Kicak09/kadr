#!/bin/bash
# Makes test/samples: small recordings of every kind that cameras, telephones and accidents produce. Needs ffmpeg with libx264, libx265, libvpx.
# They are only made anew when a kind is added, so that the tests need no ffmpeg.
set -e
cd "$(dirname "$0")"; mkdir -p samples; cd samples
f() { ffmpeg -v error -y "$@"; }
picture="testsrc2=size=320x180:rate=30:duration=2"; tone="sine=frequency=440:sample_rate=48000:duration=2"; small="-c:v libx264 -preset veryslow -crf 34 -pix_fmt yuv420p"
f -f lavfi -i $picture $small bez-dzwieku.mp4
f -f lavfi -i $picture -f lavfi -i $tone $small -c:a aac -ac 1 mono.mp4
f -display_rotation 90 -i mono.mp4 -c copy pion.mov
f -f lavfi -i $picture -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=2" $small -c:a aac -ac 2 dzwiek-44.mp4
f -f lavfi -i $picture -f lavfi -i "sine=frequency=440:sample_rate=48000:duration=2,pan=5.1|FL=0.1*c0|FR=0.1*c0|FC=c0|LFE=0*c0|BL=0*c0|BR=0*c0" $small -c:a aac dzwiek-51.mp4
f -f lavfi -i $picture -f lavfi -i "sine=frequency=440:sample_rate=96000:duration=2" $small -c:a pcm_s24le dzwiek-96.mov
f -f lavfi -i $picture -f lavfi -i $tone $small -c:a ac3 dzwiek-ac3.mp4
f -f lavfi -i "$picture,select='if(lt(t,1),1,not(mod(n,4)))'" -fps_mode vfr $small zmienne-klatki.mp4
f -f lavfi -i "$picture,format=yuv420p10le" -c:v libx264 -preset veryslow -crf 34 -pix_fmt yuv420p10le -profile:v high10 h264-10bit.mp4
f -f lavfi -i "$picture,format=yuv420p10le" -c:v libvpx-vp9 -crf 45 -b:v 0 -pix_fmt yuv420p10le -color_primaries bt2020 -color_trc arib-std-b67 -colorspace bt2020nc hdr-hlg.webm
f -f lavfi -i $picture -f lavfi -i $tone -c:v libx265 -preset slow -crf 34 -pix_fmt yuv420p -x265-params log-level=error -tag:v hvc1 -c:a aac hevc.mov
f -f lavfi -i "$picture,format=yuv420p10le" -f lavfi -i $tone -c:v libx265 -preset slow -crf 34 -pix_fmt yuv420p10le -x265-params "log-level=error:colorprim=bt2020:transfer=arib-std-b67:colormatrix=bt2020nc" -color_primaries bt2020 -color_trc arib-std-b67 -colorspace bt2020nc -tag:v hvc1 -c:a aac hevc-hdr.mov
f -f lavfi -i "testsrc2=size=160x90:rate=10:duration=1" -c:v prores_ks -profile:v 0 prores.mov
f -f lavfi -i "testsrc2=size=320x180:rate=25:duration=2" -f lavfi -i $tone -c:v mpeg4 -q:v 8 -c:a libmp3lame stary-aparat.avi
f -f lavfi -i $picture -frames:v 1 -compression_algo lzw zdjecie.tiff
f -f lavfi -i $picture -frames:v 1 zdjecie.png; heif-enc -q 50 zdjecie.png -o zdjecie.heic; rm zdjecie.png
f -f lavfi -i $picture -f lavfi -i $tone $small -c:a aac -movflags +faststart caly.mp4
size=$(stat -c %s caly.mp4); head -c $((size * 6 / 10)) caly.mp4 > uciety-koniec.mp4
size=$(stat -c %s mono.mp4); head -c $((size * 7 / 10)) mono.mp4 > uciety-bez-spisu.mp4; rm caly.mp4
f -f lavfi -i "testsrc2=size=320x180:duration=1:rate=1" -frames:v 1 obrazek.png; mv obrazek.png obrazek-jako-film.mp4; cp bez-dzwieku.mp4 film-jako-obrazek.jpg
printf 'To nie jest film.\n' > tekst.mp4; : > pusty.mp4
f -f lavfi -i "sine=frequency=440:sample_rate=96000:duration=2" -c:a flac dzwiek.flac
ls -la
