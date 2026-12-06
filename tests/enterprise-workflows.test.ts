import {describe,expect,it} from "vitest";
import {calculateLine,parseRand,parseQuantity} from "../src/lib/billing-preview";
import {practiceWorkflows,isPracticeWorkflow} from "../src/lib/practice-workflows";
describe("draft estimate integer cents",()=>{
 it("uses exact minor units",()=>{expect(parseRand("1.01")).toBe(101);expect(calculateLine("0.10","3")).toBe(30);expect(calculateLine("1.01","0.50")).toBe(51);});
 it("rejects malformed and excessive values",()=>{for(const value of ["-1","1e3","1.001","NaN","10000000",""])expect(parseRand(value)).toBeNull();expect(parseQuantity("0")).toBeNull();expect(calculateLine("1","0")).toBeNull();});
});
describe("specialist workflow library",()=>{
 it("contains unique task titles within each workflow",()=>{expect(Object.keys(practiceWorkflows).length).toBe(12);for(const pack of Object.values(practiceWorkflows)){expect(new Set(pack.tasks).size).toBe(pack.tasks.length);expect(pack.tasks.every(task=>task.length>=2&&task.length<=200)).toBe(true);}});
 it("rejects unknown and inherited workflow names",()=>{expect(isPracticeWorkflow("litigation")).toBe(true);expect(isPracticeWorkflow("__proto__")).toBe(false);expect(isPracticeWorkflow("constructor")).toBe(false);});
});
