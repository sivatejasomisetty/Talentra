const {chromium}=require('playwright')
const assert=require('node:assert/strict')
;(async()=>{
 const browser=await chromium.launch({channel:'chrome'})
 try{
  const page=await browser.newPage()
  page.setDefaultTimeout(5000)
  const errors=[]
  page.on('pageerror',error=>errors.push(error.message))
  if(process.env.TEST_BUILD){
   const path=require('node:path')
   const build=path.resolve(__dirname,'../../frontend/.next')
   await page.route('https://preview.test/**',route=>{
    const url=new URL(route.request().url())
    if(url.pathname==='/')return route.fulfill({path:path.join(build,'server/app/index.html')})
    if(url.pathname==='/benchmark')return route.fulfill({path:path.join(build,'server/app/benchmark.html')})
    if(url.pathname==='/auth/browser')return route.fulfill({json:{}})
    if(url.pathname.startsWith('/_next/static/'))return route.fulfill({path:path.join(build,url.pathname.slice(7))})
    return route.fulfill({status:404})
   })
  }
  await page.goto(process.env.TEST_BUILD?'https://preview.test/':process.env.TEST_ORIGIN||'http://127.0.0.1:3147/',{waitUntil:'networkidle'})
  const report=require('../../frontend/app/benchmark/results.json')
  const count=n=>n.toLocaleString('en-US')
  assert.equal(await page.locator('input[type=file]').count(),0)
  assert.equal(await page.locator('#headline').textContent(),count(report.total))
  await page.locator('.months button').first().click()
  const first=report.cells[0][0].slice(0,7)
  assert.equal(await page.locator('#headline').textContent(),count(report.cells.filter(row=>row[0].startsWith(first)).reduce((n,row)=>n+row[3],0)))
  await page.selectOption('[aria-label="Submission dates"]','30')
  await page.getByRole('button',{name:/campus/i}).click()
  const end=Date.parse(report.at.slice(0,10))
  const expected=report.cells.filter(r=>r[1]==='campus'&&Date.parse(r[0])>=end-29*86400000).reduce((n,r)=>n+r[3],0)
  assert.equal(await page.locator('#headline').textContent(), count(expected))
  await page.getByText('Reset filters').click()
  for(const tab of ['Overview','Integrity','Performance']){
   await page.getByRole('button',{name:tab,exact:true}).click()
   for(const width of [390,768,1440]){
    await page.setViewportSize({width,height:900})
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width)
   }
   if(tab==='Overview'&&process.env.PREVIEW_PATH)await page.screenshot({path:process.env.PREVIEW_PATH})
  }
  await page.selectOption('[aria-label="Execution percentile"]','p50')
  assert.equal(await page.locator('.comparison-row:visible').count(),12)
  assert.ok((await page.locator('.slowest').textContent()).includes('p50'))
  assert.deepEqual(errors,[])
  console.log('Automatic report, cross-filters, evidence tabs and responsive widths passed')
 }finally{await browser.close()}
})()
