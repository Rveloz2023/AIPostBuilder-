const {test,expect}=require('playwright/test'),fs=require('fs'),path=require('path');
const html=fs.readFileSync(path.join(__dirname,'..','index.html'),'utf8');
// The access rules name these collections; a new one must be added to the rules as well.
const OK=['businesses','weeks','settings','signatures','requests'];
const stub=()=>{window.__paths=[];const note=p=>{window.__paths.push(p)};
 const none={exists:false,id:'x',data:()=>undefined,metadata:{fromCache:false}},empty={docs:[],size:0,empty:true,docChanges:()=>[],metadata:{fromCache:false}};
 const doc=p=>(note(p),{id:p.split('/').pop(),path:p,get:async()=>none,set:async()=>{},update:async()=>{},delete:async()=>{},onSnapshot:f=>{setTimeout(()=>f(none));return()=>{}},collection:c=>col(p+'/'+c)});
 const col=p=>{note(p);const q={path:p,get:async()=>empty,onSnapshot:f=>{setTimeout(()=>f(empty));return()=>{}},doc:i=>doc(p+'/'+(i||'new'))};q.where=q.orderBy=q.limit=()=>q;return q};
 window.claude={use:async n=>n==='db'?{doc,collection:col}:null}};
test('the app only uses the five protected collections',async({page})=>{
 await page.addInitScript(stub);await page.route('**/*',r=>r.request().url()==='https://app.test/'?r.fulfill({contentType:'text/html',body:html}):r.abort());
 await page.goto('https://app.test/');await expect.poll(()=>page.evaluate(()=>window.__paths.length)).toBeGreaterThan(3);await page.waitForTimeout(500);
 const used=[...new Set((await page.evaluate(()=>window.__paths)).map(p=>p.split('/')[0]))];expect(used.filter(x=>!OK.includes(x))).toEqual([]);
 const named=[...html.matchAll(/\b(?:collection|doc)\(\s*['"`]([a-z]+)/g)].map(m=>m[1]);expect(named.length).toBeGreaterThan(5);expect(named.filter(x=>!OK.includes(x))).toEqual([])});
test('without the database the page shows no customer data and does not crash',async({page})=>{
 const errs=[];page.on('pageerror',e=>errs.push(e.message));await page.addInitScript(()=>{window.claude={use:async()=>null}});
 await page.route('**/*',r=>r.request().url()==='https://app.test/'?r.fulfill({contentType:'text/html',body:html}):r.abort());await page.goto('https://app.test/');await page.waitForTimeout(1000);
 expect(errs).toEqual([]);expect(await page.locator('#pick option[value^="b"]').count()).toBe(0)});
