const assert = require("node:assert/strict");
const {chromium} = require("playwright");
const {spawn} = require("node:child_process");
const path = require("node:path");
const {randomUUID} = require("node:crypto");

(async()=>{
 const root = path.resolve(__dirname,"../../frontend");
 const managed=!!process.env.TALENTRA_TEST_PORT;
 const port=managed?Number(process.env.TALENTRA_TEST_PORT):3172;
 assert.ok(Number.isInteger(port)&&port>0&&port<=65535);
 const password=managed?process.env.TALENTRA_DEMO_PASSWORD:randomUUID();
 assert.ok(password);
 const base="http://127.0.0.1:"+port;
 const child=managed?null:spawn(process.execPath,["node_modules/next/dist/bin/next","start","-H","127.0.0.1","-p",String(port)],{
   cwd:root,env:{...process.env,TALENTRA_DEMO_PASSWORD:password},stdio:"ignore"
 });
 let browser;
 try{
   browser=await chromium.launch({channel:"chrome"});
   const page=await browser.newPage();
   page.setDefaultTimeout(5000);
   const errors=[];
   page.on("pageerror",e=>errors.push(e.message));
   let requests=0;
   page.on("request",r=>{if(new URL(r.url()).pathname.startsWith("/api/")) requests++;});
   for(let n=0;n<35;n++){
     if(child && child.exitCode!==null)throw Error("Test server stopped");
     if(await fetch(base+"/login/test-session").then(r=>r.ok).catch(()=>false)) break;
     await page.waitForTimeout(300);
   }
   await page.goto(base+"/login",{waitUntil:"networkidle"});
   const choices=page.locator(".roleList button");
   assert.equal(await choices.count(),10);
   const pass=page.getByLabel("Local test password");
   await pass.fill(randomUUID());
   await page.locator(".enter").click();
   await page.getByText(/Test sign-in failed/).waitFor();
   assert.equal(await page.locator(".desk").count(),0);
   const emails=new Set();
   for(let i=0;i<10;i++){
     const width=[360,768,1440][i%3];
     await page.setViewportSize({width,height:810});
     await choices.nth(i).click();
     const role=await page.locator(".entryForm h2").textContent();
     const email=await page.getByLabel("Test email").inputValue();
     assert(email.endsWith("@talentra.test"));
     emails.add(email);
     assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width);
     await pass.fill(password);
     await page.locator(".enter").click();
     await page.locator(".desk").waitFor();
     const heading=role==="Placement officer"?"Campus placements.":role+" workspace.";
     assert.equal(await page.locator(".desk h1").textContent(),heading);
     if(role==="Placement officer") await page.getByRole("region",{name:"Placement report"}).waitFor();
     if(role==="Student") await page.getByRole("button",{name:"Share sample application"}).waitFor();
     assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width);
     await page.getByText("Sign out",{exact:true}).click();
   }
   assert.equal(emails.size,10);
   assert.equal(requests,0);
   assert.equal((await page.context().cookies()).length,0);
   assert.deepEqual(errors,[]);
   console.log("All 10 test views, rejection, logout, viewport sizes and isolation passed");
 }finally{child?.kill();await browser?.close();}
})();
