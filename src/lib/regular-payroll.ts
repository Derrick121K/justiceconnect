// SARS 2027 tax year (2026-03-01 through 2027-02-28).
// Restricted estimate: constant monthly taxable salary, no other adjustments or credits.
// Sources: https://www.sars.gov.za/tax-rates/income-tax/rates-of-tax-for-individuals/
// https://www.sars.gov.za/types-of-tax/unemployment-insurance-fund/
export function estimateRegularPayroll(grossMinor:number,period:string,ageBand:string){
 if(!Number.isSafeInteger(grossMinor)||grossMinor<0||grossMinor>999999999||!/^2026-(0[3-9]|1[0-2])$|^2027-0[12]$/.test(period)||!["under65","65to74","75plus"].includes(ageBand))return null;
 const annual=grossMinor*12;
 const bands=[[24510000,18],[38310000,26],[53020000,31],[69580000,36],[88700000,39],[187860000,41],[Number.MAX_SAFE_INTEGER,45]] as const;
 let taxNumerator=0,previous=0;
 for(const [ceiling,rate] of bands){taxNumerator+=Math.max(0,Math.min(annual,ceiling)-previous)*rate;previous=ceiling;if(annual<=ceiling)break;}
 const rebate=1782000+(ageBand==="under65"?0:976500)+(ageBand==="75plus"?324900:0);
 const paye=Math.max(0,Math.round((taxNumerator-rebate*100)/1200));
 const uif=Math.round(Math.min(grossMinor,1771200)/100);
 return {grossMinor,payeMinor:paye,uifMinor:uif,employerUifMinor:uif,netMinor:grossMinor-paye-uif,taxYear:2027};
}
