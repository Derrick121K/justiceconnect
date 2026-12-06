import {describe,it,expect} from "vitest";
import {allowedReportTransitions,isReportCategory,reportCategoryLabel} from "../src/lib/compliance-reports";
describe("Compliance report lifecycle",()=>{
 it("allows investigation, resolution, reopening and closure in order",()=>{expect(allowedReportTransitions("submitted")).toEqual(["investigating"]);expect(allowedReportTransitions("investigating")).toEqual(["resolved"]);expect(allowedReportTransitions("resolved")).toEqual(["investigating","closed"]);expect(allowedReportTransitions("closed")).toEqual([]);});
 it("rejects unknown categories and prototype keys",()=>{expect(isReportCategory("security_incident")).toBe(true);expect(isReportCategory("constructor")).toBe(false);expect(isReportCategory("unknown")).toBe(false);expect(reportCategoryLabel("privacy")).toBe("Privacy concern");});
});
