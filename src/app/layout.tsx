import type { Metadata } from "next";
import Link from "next/link";
import { PwaRegister } from "@/components/pwa-register";
import "./globals.css";

export const metadata: Metadata = {
  title: "JusticeConnect | Find trusted legal help in South Africa",
  description: "Connect with legal practitioners and law firms across all nine South African provinces.",
  applicationName: "JusticeConnect and JCStudio",
  manifest: "/manifest.webmanifest",
  appleWebApp: { capable: true, statusBarStyle: "black-translucent", title: "JCStudio" },
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return <html lang="en-ZA"><body><PwaRegister />{process.env.NEXT_PUBLIC_JC_BOARD_PILOT==="true"&&process.env.NEXT_PUBLIC_SUPABASE_URL==="http://127.0.0.1:57421"&&<div className="board-pilot-banner"><strong>FICTIONAL BOARD PILOT</strong> · Presentation only. No real clients, funds or legal filings. <Link href="/board-demo">Presentation navigation</Link></div>}{children}</body></html>;
}
