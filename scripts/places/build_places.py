import json, math, sys
ne, out, worldp = sys.argv[1], sys.argv[2], sys.argv[3]
world = json.load(open(worldp))
countries = world['countries'] if isinstance(world, dict) else world
ids = {c['id'] for c in countries}
pp = json.load(open(f'{ne}/ne_10m_populated_places.geojson'))['features']
alias = {'SDS':'SSD','KOS':'XKX','PSX':'PSE','SAH':'ESH'}
def cid(a): 
    a = alias.get(a, a); return a if a in ids else None
allp = []
for f in pp:
    p = f['properties']; c = cid(p['ADM0_A3'])
    if c: allp.append((p['LATITUDE'], p['LONGITUDE'], c, p.get('NAME_ZH') or p['NAME'], p.get('POP_MAX') or 0, p.get('NAME_EN') or p['NAME']))
def dist(a,b,c,d):
    la1,la2=math.radians(a),math.radians(c); dl=math.radians(d-b)
    return 6371*math.acos(max(-1,min(1,math.sin(la1)*math.sin(la2)+math.cos(la1)*math.cos(la2)*math.cos(dl))))
def nearest(lat,lon):
    best=None
    for q in allp:
        if abs(q[0]-lat)>6: continue
        d=dist(lat,lon,q[0],q[1])
        if best is None or d<best[0]: best=(d,q)
    return best
r3=lambda v: round(v,3)
cities=[]
for f in pp:
    p=f['properties']; c=cid(p['ADM0_A3'])
    if not c: continue
    cap = 1 if p.get('ADM0CAP') else 0
    pop = p.get('POP_MAX') or 0
    if pop < 300000 and not cap: continue
    name = (p.get('NAME_ZH') or p['NAME']).replace('市','') if (p.get('NAME_ZH') or '').endswith('市') and len(p.get('NAME_ZH'))>2 else (p.get('NAME_ZH') or p['NAME'])
    cities.append([name, c, r3(p['LATITUDE']), r3(p['LONGITUDE']), int(pop/1000), cap, p.get('NAME_EN') or p['NAME']])
cities.sort(key=lambda x:-x[4])
ports=[]
for f in json.load(open(f'{ne}/ne_10m_ports.geojson'))['features']:
    p=f['properties']; lon,lat=f['geometry']['coordinates'][:2]
    nb=nearest(lat,lon)
    if not nb or nb[0]>400: continue
    d,q=nb
    near = d < 25 and q[4] > 50000
    name = (q[3]+'港') if near else p['name']
    ports.append([name, q[2], r3(lat), r3(lon), p['scalerank'], (q[5]+' Port') if near else p['name']])
ports.sort(key=lambda x:x[4])
airports=[]
for f in json.load(open(f'{ne}/ne_10m_airports.geojson'))['features']:
    p=f['properties']
    if 'military' in p['type'] and 'major' not in p['type'] and 'mid' not in p['type']: continue
    if p['type'] in ('spaceport','military'): continue
    lon,lat=f['geometry']['coordinates'][:2]
    nb=nearest(lat,lon)
    if not nb or nb[0]>400: continue
    name = p.get('name_zh') or p.get('name_en') or p['name']
    airports.append([name, nb[1][2], r3(lat), r3(lon), p['scalerank'], p.get('iata_code') or '', p.get('name_en') or p['name']])
airports.sort(key=lambda x:x[4])
data={"source":"Natural Earth (public domain)","cities":cities,"ports":ports,"airports":airports}
json.dump(data, open(out,'w'), ensure_ascii=False, separators=(',',':'))
print(len(cities), len(ports), len(airports), len(ids))
