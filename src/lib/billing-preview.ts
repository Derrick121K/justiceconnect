// Exact integer-cent calculations for non-issued estimates only.
export function parseRand(value:string):number|null {
  if(!/^\d{1,7}(?:\.\d{1,2})?$/.test(value))return null;
  const [whole,fraction=""]=value.split(".");
  return Number(whole)*100+Number(fraction.padEnd(2,"0"));
}
export function parseQuantity(value:string):number|null {
  if(!/^\d{1,4}(?:\.\d{1,2})?$/.test(value))return null;
  const [whole,fraction=""]=value.split(".");
  const result=Number(whole)*100+Number(fraction.padEnd(2,"0"));
  return result>0?result:null;
}
export function calculateLine(rate:string,quantity:string):number|null {
  const cents=parseRand(rate);const hundredths=parseQuantity(quantity);
  if(cents===null||hundredths===null)return null;
  // product is bounded below Number.MAX_SAFE_INTEGER; half-up rounding to cents.
  return Math.floor((cents*hundredths+50)/100);
}
export function formatMinor(value:number|string):string {
  const n=Number(value);if(!Number.isSafeInteger(n))return "Unavailable";
  return new Intl.NumberFormat("en-ZA",{style:"currency",currency:"ZAR"}).format(n/100);
}
