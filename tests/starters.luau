local seen = {}
for _, name in ipairs(Presets.names) do
 local d = Presets.get(name)
 assert(Core.schema(d) and #Core.validate(d)==0, name)
 for _, s in ipairs(d.samples) do
  assert(Core.select(d,s.root,100,{}),name)
  seen[s.assets[1]]=true
 end
 if d.kind=="Keyboard" then for note=21,108 do assert(Core.select(d,note,100,{}),name.." coverage "..note) end end
 local other = Presets.get(name)
 d.samples[1].assets[1]="changed"
 assert(other.samples[1].assets[1]~="changed", "Preset aliases mutable draft")
end
local count=0;for _ in pairs(seen) do count+=1 end
assert(#Presets.names==15 and count==63)
print("PASS: 15 starter presets, 63 unique assets, coverage and draft isolation")
