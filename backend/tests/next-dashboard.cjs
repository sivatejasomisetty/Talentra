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
  await page.locator('#stage-list button').nth(1).click()
  assert.equal(await page.locator('#headline').textContent(),'520')
  await page.getByRole('link',{name:'Sources'}).click()
  await page.selectOption('[aria-label="Submission period"]','recent')
  assert.equal(await page.locator('#aging').textContent(),'130')
  await page.getByRole('link',{name:'Activity'}).click()
  await page.selectOption('[aria-label="Monthly series"]','3')
  assert.equal(await page.locator('#activity + .charts .comparison-row').count(),6)
  await page.getByRole('link',{name:'Demand'}).click()
  await page.getByText('Skills in demand',{exact:true}).waitFor()
  await page.getByRole('link',{name:'Top jobs'}).click()
  await page.fill('[aria-label="Search jobs"]','Mumbai')
  assert.equal(await page.locator('tbody tr').count(),1)
  for(const width of [390,768,1440]){
   await page.setViewportSize({width,height:900})
   assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width)
  }
  await page.getByRole('link',{name:/Open benchmark report/}).click()
  await page.waitForLoadState('networkidle')
  const report={kind:'talentra-scale-v1',at:'2026-12-22T10:00:00Z',total:3100000,jobs:100000,
   cells:[['2026-09-11','direct','applied',3000000],['2026-12-21','campus','joined',25000],['2026-12-21','direct','applied',75000]]}
  const upload=data=>page.setInputFiles('#capture',{name:'fixture.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(data))})
  await upload(report)
  await page.getByText('3,100,000',{exact:true}).waitFor()
  await page.selectOption('[aria-label="Submission dates"]','30')
  assert.equal(await page.locator('#headline').textContent(),'100,000')
  await page.getByRole('button',{name:/campus/i}).click()
  assert.equal(await page.locator('#headline').textContent(),'25,000')
  await page.setViewportSize({width:390,height:844})
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),390)
  const audit={checked:report.at,source:'talentra_bench',audit:{profiles:1000000,applicants:1000000,applications:report.total,jobs:report.jobs,unassigned:0,missing:2,broken:0}}
  const timing={snapshot:report.at,runs:5,queries:[{label:'Q01: Search',execution_ms:[1,2,3,4,5],p50:3,p95:4.8,p99:4.96}]}
  const evidence=()=>page.setInputFiles('#capture',[report,audit,timing].map((item,i)=>({name:i+'.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(item))})))
  await evidence()
  await page.getByText('4.8 ms').waitFor()
  await page.selectOption('[aria-label="Execution percentile"]','p50')
  await page.getByText('3 ms',{exact:true}).waitFor()
  audit.checked='2020-01-01'
  await evidence()
  await page.getByText(/totals disagree/).waitFor()
  assert.equal(await page.locator('#headline').count(),0)
  await upload({...report,total:1})
  await page.getByText(/totals disagree/).waitFor()
  assert.equal(await page.locator('#headline').count(),0)
  assert.deepEqual(errors,[])
  console.log('Dashboard stages, cohorts, jobs and responsive widths passed')
 }finally{await browser.close()}
})()
