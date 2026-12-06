import {describe,expect,it} from "vitest";
import {estimateRegularPayroll} from "../src/lib/regular-payroll";
describe("restricted SARS 2027 regular salary estimator",()=>{
 it("handles primary rebate threshold and UIF cap",()=>{expect(estimateRegularPayroll(825000,"2026-12","under65")?.payeMinor).toBe(0);expect(estimateRegularPayroll(2000000,"2026-12","under65")).toMatchObject({payeMinor:211500,uifMinor:17712,employerUifMinor:17712,netMinor:1770788});});
 it("handles age rebates",()=>{expect(estimateRegularPayroll(1200000,"2026-12","65to74")?.payeMinor).toBe(0);});
 it("fails closed outside the tax year or invalid inputs",()=>{expect(estimateRegularPayroll(1000000,"2027-03","under65")).toBeNull();expect(estimateRegularPayroll(-1,"2026-12","under65")).toBeNull();expect(estimateRegularPayroll(1000000,"2026-12","unknown")).toBeNull();});
});
