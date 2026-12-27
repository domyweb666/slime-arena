import json,struct,sys
d=open(sys.argv[1],'rb').read()
n=struct.unpack('<I',d[12:16])[0];g=json.loads(d[20:20+n])
print(g.get('extensionsUsed'),g.get('extensionsRequired'),g.get('images'),g['materials'])
for m in g['meshes']:
  for p in m['primitives']: print(p['attributes'],g['accessors'][p['indices']]['count']/3,g['accessors'][p['attributes']['POSITION']])
par={}
for i,x in enumerate(g['nodes']):
    for c in x.get('children',[]):par[c]=i
for i,x in enumerate(g['nodes']):
    print(i,x.get('name'),'<',par.get(i),[round(v,3) for v in x.get('translation',[0,0,0])],[round(v,2) for v in x.get('rotation',[0,0,0,1])],x.get('scale'),'mesh' if 'mesh' in x else '')
print(len(g.get('animations',[])))
