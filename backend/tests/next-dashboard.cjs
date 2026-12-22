const {chromium}=require('playwright')
const assert=require('node:assert/strict')
;(async()=>{
 const browser=await chromium.launch({channel:'chrome'})
 try{
  const page=await browser.newPage()
  page.setDefaultTimeout(5000)
  const errors=[]
  page.on('pageerror',error=>errors.push(error.message))
  await page.goto('http://127.0.0.1:3147/',{waitUntil:'networkidle'})
  await page.locator('#stage-list button').nth(1).click()
  assert.equal(await page.locator('#headline').textContent(),'520')
  await page.selectOption('[aria-label="Submission period"]','recent')
  assert.equal(await page.locator('#aging').textContent(),'130')
  await page.fill('[aria-label="Search jobs"]','Mumbai')
  assert.equal(await page.locator('tbody tr').count(),1)
  for(const width of [390,768,1440]){
   await page.setViewportSize({width,height:900})
   assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width)
  }
  assert.deepEqual(errors,[])
  console.log('Dashboard stages, cohorts, jobs and responsive widths passed')
 }finally{await browser.close()}
})()
