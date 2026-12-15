"""Build a memory-mappable ring index from timezone-boundary-builder's land polygons."""
import hashlib, json, struct, sys, zipfile
from pathlib import Path

source = Path(sys.argv[1])
if hashlib.sha256(source.read_bytes()).hexdigest() != "2d160501c844d382233f30b0cd0db2533fe17f93a118a3d38959fe73e3ac20c3":
    raise SystemExit("Expected the 2026f timezones.geojson.zip release")
with zipfile.ZipFile(source) as z:
    zones = json.loads(z.read("combined.json"))["features"]
with open(sys.argv[2], "wb") as out:
    for item in zones:
        tz = item["properties"]["tzid"].encode()
        g = item["geometry"]
        assert g["type"] in ("Polygon", "MultiPolygon")
        for polygon in ([g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]):
            out.write(struct.pack("<II", len(tz), len(polygon)) + tz)
            for ring in polygon:
                points = [(round(x*1000000), round(y*1000000)) for x,y in ring]
                x,y = zip(*points)
                out.write(struct.pack("<iiiiI",min(x),min(y),max(x),max(y),len(points)))
                out.write(b"".join(struct.pack("<ii",*p) for p in points))
print("Indexed",len(zones),"zones")
