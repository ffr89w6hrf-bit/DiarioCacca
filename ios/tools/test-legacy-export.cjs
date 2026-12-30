const vm=require("vm"), fs=require("fs"), assert=require("assert");
const src=fs.readFileSync("index.html","utf8").split("<script>")[1].split("</script>")[0];
const entries={"2026-09-10":{count:3,note:"Nota di prova"},"2026-09-12":{count:0,note:"Solo nota"}};
const raw=JSON.stringify(entries);let writes=0, shared;
const elements={};const element=id=>elements[id]??=( {appendChild(){},addEventListener(n,f){this[n]=f},showModal(){},close(){},value:"",innerHTML:"",textContent:""} );
const globals={Date,Intl,JSON,console,File,localStorage:{getItem:k=>{assert.equal(k,"diarioCaccaCalendarV1");return raw},setItem(){writes++}},document:{querySelector:element,createElement:()=>element(Symbol())},navigator:{canShare:()=>true,share:async v=>{shared=v.files[0]}},alert:message=>{throw Error(message)},setTimeout};
for(const id of ["prev","next","plus","minus","close","form","clear"])globals[id]=element("#"+id);
vm.createContext(globals);vm.runInContext(src,globals);
(async()=>{await element("#backupExport").click();assert.equal(writes,0);assert.equal(shared.name,"DiarioCacca-storico.json");const copy=JSON.parse(await shared.text());assert.equal(copy.format,"diarioCaccaCalendarV1");assert.deepEqual(copy.days,entries);console.log("PASS: file export preserves all dates/counts/notes and never writes localStorage");})().catch(err=>{console.error(err);process.exit(1)});
