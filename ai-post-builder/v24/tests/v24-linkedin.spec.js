const {test,expect}=require('playwright/test');const fs=require('fs');
const src=fs.readFileSync(__dirname+'/v19-security.spec.js','utf8');
const {boot,biz,post,week}=new Function('require','__dirname','test',src.slice(0,src.indexOf("test('A injected")).replace('const {test,expect}','const {expect}')+';return{boot,biz,post,week}')(require,__dirname,test);
// The LinkedIn version is a stand-in answer. No real Claude, Gmail or Buffer is reached.
async function start(page,text){await page.addInitScript(t=>{let v;Object.defineProperty(window,'claude',{configurable:true,get:()=>v,set:c=>{const u=c.use;v={use:async n=>n==='sample'?{json:async()=>({text:t,claims:[]})}:u(n)}}})},text);
 await boot(page,{'businesses/b1':biz(),'weeks/w1':week([0,1,2,3,4].map(n=>post(n)))});await page.selectOption('#pick','b1');await page.click('#goBuild');await page.click('#weeks .open')}
const LONG='A longer LinkedIn text about water heater repair. '.repeat(16).trim();
test('LinkedIn: written, must be confirmed before copying, and never emailed or sent',async({page})=>{await start(page,LONG);
 const was=await page.evaluate(()=>T.S['weeks/w1'].posts[0].text);await page.click('[data-xw=li][data-i="0"]');await expect(page.locator('#xt0li')).toHaveValue(LONG);await expect(page.locator('#xb0li')).toBeDisabled();
 await page.check('#xy0li');await expect(page.locator('#xb0li')).toBeEnabled();await expect.poll(()=>page.evaluate(()=>T.S['weeks/w1'].posts[0].more?.li?.yes)).toBe(true);
 expect(await page.evaluate(()=>T.S['weeks/w1'].posts[0].text)).toBe(was);await expect(page.locator('#apprView')).not.toContainText('A longer LinkedIn text');
 expect(await page.evaluate(()=>T.calls.filter(c=>/send|buffer/.test(c[1])).length)).toBe(0);expect(page.errs).toEqual([])});
test('LinkedIn: text over 3000 characters cannot be copied',async({page})=>{await start(page,'x'.repeat(3100));await page.click('[data-xw=li][data-i="0"]');await expect(page.locator('#xn0li')).toHaveClass(/over/);await expect(page.locator('#xb0li')).toBeDisabled();await expect(page.locator('#xy0li')).toBeDisabled()});
test('LinkedIn: markup in the answer stays text',async({page})=>{await start(page,'</textarea><img src=x onerror="pwn(1)">');await page.click('[data-xw=li][data-i="0"]');await expect(page.locator('#xt0li')).toHaveValue(/<img/);expect(await page.evaluate(()=>T.bad.length)).toBe(0);expect(page.errs).toEqual([])});
