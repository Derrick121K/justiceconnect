import { expect, it } from "vitest";
import { googleCalendarUrl } from "../src/lib/google-calendar";

it("exports only availability and preserves an overnight South African hearing",()=>{
  const url = new URL(googleCalendarUrl("2026-12-06T23:30:00+02:00","2026-12-07T01:15:00+02:00"));
  expect(url.origin).toBe("https://calendar.google.com");
  expect(Object.fromEntries(url.searchParams)).toEqual({action:"TEMPLATE",text:"Private appointment",
    ctz:"Africa/Johannesburg",dates:"20261206T213000Z/20261206T231500Z"});
});
