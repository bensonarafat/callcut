import type { Metadata, Viewport } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "Callcut Social Agent — Live AI Studio & Autonomous Content Manager",
  description:
    "Build custom AI Agents & Sub-Agents, generate brand-grounded Seedance 2.5 / 2.0 videos via ElevenLabs, watch live agent cursors work on your canvas, and publish across every social channel.",
  manifest: "/manifest.webmanifest",
};

export const viewport: Viewport = {
  themeColor: "#0C0E10",
  width: "device-width",
  initialScale: 1,
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en" className="dark">
      <body className="min-h-screen bg-[#0C0E10] text-white antialiased selection:bg-[#AEDB49]/30 selection:text-[#C3EA64]">
        {children}
      </body>
    </html>
  );
}
