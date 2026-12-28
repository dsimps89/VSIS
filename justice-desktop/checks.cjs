const fs=require('fs'),assert=require('assert'),vm=require('vm')
const el={},document={getElementById:n=>el[n]??={value:'',innerHTML:'',getTotalLength:()=>50,getPointAtLength:()=>({x:50,y:40}),setAttribute(){}}}
const ctx={document,location:{protocol:'https:'},window:{},console,scrollTo(){},clearInterval,setInterval:()=>0,assert,confirm:()=>true,localStorage:{getItem(){},setItem(){}},data:{rows:[['Homicide',1,1,1,1,1,1]],history:[],stages:[]}}
ctx.window=ctx
const code=fs.readFileSync('VSIS.html','utf8').split('<script>')[1].split('</script>')[0]
vm.runInNewContext(code+`
for(let p=0;p<7;p++){go(p);console.log(p,$('app').innerHTML.length);assert($('app').innerHTML.includes('<h1>'))}
assert.equal(sum(counts),181);assert.equal(ck.length,23);assert.equal(staff.length,9)
priv=data;go(3);assert($('app').innerHTML.includes('Homicide'))
go(4);$('label').value='Demo';$('csv').value=demo;saveCSV();assert.equal(page,1);assert.equal(series().length,12)
for(let v of ['period,count\\n2025,1\\n2027,2','period,count\\n2024,1\\n2025,-1','period,count\\n2024,1\\n2024,2'])assert.throws(()=>parse(v))
for(let i=0;i<23;i++){source='CKPS';cat=i;go(1);assert(!$('curve').innerHTML.includes('NaN'))}
for(cars=8;cars<17;cars++)for(load=0;load<3;load++){go(2);assert(!$('cap').innerHTML.includes('undefined'))}
assert.equal(study.dots.length,1083);assert.equal(sum(study.days),1083);assert.equal(sum(study.daily.map(x=>x[1])),5782)
scene=1;go(0);assert($('annualTotal').innerHTML.includes('1,083'))
scene=2;go(0);assert($('studyBody').innerHTML.includes('5,782'))
const f=new Uint8Array(4*320*240)
for(let y=20;y<180;y++)for(let x=50;x<180;x++)f[4*(320*y+x)]=255
assert.equal(isolate(f,new Uint8Array(f.length),120).size,20800)


`,ctx)
vm.runInNewContext(code+`
go(10);assert.equal(scoresFor(priorities).length,7);assert($("robust").innerHTML.includes("sensitivity"))
go(6)
assert($('app').innerHTML.includes("Create invitation"))
const demoPacket=JSON.stringify({id:'2b50d9ca-e311-454f-92db-3b6a0e9af9d0',time:1777730000000,name:'Sample',version:1,csv:demo})
acceptSnapshot(demoPacket);acceptSnapshot(demoPacket)
assert.equal(Object.keys(db).length,1)
assert.throws(()=>decodePacket(demoPacket.replace('Sample','<bad>')))
assert.throws(()=>decodePacket(demoPacket.replace('2025-01','2025-03')))
assert.equal(Object.values(db)[0].rows.length,12)
console.log("Snapshot checks passed")
`,{...ctx,window:ctx})
