const {chromium}=require('playwright-core');
const assert=require('node:assert/strict');
const {readFileSync}=require('node:fs');
const {pathToFileURL}=require('node:url');
const path=require('node:path');

async function test(){
 const root=path.resolve(process.argv[2]||'build/pairtest');
 const matrix=readFileSync(path.join(root,'pairs.bin'));
 const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH,chromiumSandbox:true});
 try{
  const page=await browser.newPage({offline:true,viewport:{width:390,height:844}});
  const errors=[];
  page.on('pageerror',e=>errors.push(e.message));
  await page.goto(pathToFileURL(path.join(root,'search.html')).href);
  assert.deepEqual(errors,[]);
  const checked=await page.evaluate(()=>{
   let total=0;
   text.forEach((line,i)=>{
    if(tokens[i].length!==words[i].length||tokens[i].some((t,j)=>base(t[0])!==words[i][j]))throw Error(refs[i]);
    total+=tokens[i].length;
    if(card(i,'',new Set(words[i].keys())).querySelector('p').textContent!==line)throw Error(refs[i]);
   });
   return total;
  });
  assert.equal(checked,77431);
  for(const i of [0,1,289,3004,4900,6213]){
   const result=await page.evaluate(i=>{
    mode.value='similar';query.value=refs[i];search();
    const scores=new Array(words.length).fill(0);
    found.forEach(r=>scores[r.i]=r.count);
    return scores;
   },i);
   result.forEach((n,j)=>{
    const a=Math.min(i,j),b=Math.max(i,j);
    assert.equal(n,i===j?0:matrix[b*(b-1)/2+a]);
   });
  }
  for(const [m,q,n] of [['inside','الله',2556],['phrase','ربكما تكذبان',31],['ending','ربكما تكذبان',31],
                        ['opening','فبأي ءالاء ربكما تكذبان',31],['whole','فبأي ءالاء ربكما تكذبان',31],
                        ['marked','﴿1﴾',114],['similar','٥٥:١١',38]]){
   const result=await page.evaluate(([m,q])=>{
    mode.value=m;query.value=q;search();
    return [parseInt($('summary').textContent),document.documentElement.scrollWidth<=innerWidth];
   },[m,q]);
   assert.deepEqual(result,[n,true],m+' '+JSON.stringify(result));
  }
  await page.locator('#more').click();
  assert.equal(await page.locator('#results article').count(),38);
  await page.setViewportSize({width:1280,height:800});
  await page.locator('#results button').first().click();
  assert.equal(await page.locator('#query').inputValue(),'55:14');
  assert.deepEqual(errors,[]);
  console.log('Offline viewer passed all 6,214 text round trips, 77,431 words, 7 modes and 6 complete similarity rows.');
 }finally{await browser.close()}
}
test().catch(e=>{console.error(e);process.exitCode=1});
