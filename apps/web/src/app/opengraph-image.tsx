import { ImageResponse } from 'next/og';
export const alt = 'InvoiceTrack: invoicing and payment tracking for freelancers';
export const size = { width: 1200, height: 630 };
export const contentType = 'image/png';
export default function OpengraphImage() {
  return new ImageResponse(
    <div
      style={{
        width: '100%',
        height: '100%',
        display: 'flex',
        flexDirection: 'column',
        justifyContent: 'center',
        padding: 90,
        background: '#0b0f14',
        color: '#eef1f5',
      }}
    >
      <div style={{ display: 'flex', alignItems: 'center', gap: 24 }}>
        <svg width="88" height="88" viewBox="0 0 64 64">
          <rect width="64" height="64" rx="16" fill="#eef1f5" />
          <rect x="18" y="16" width="7" height="32" rx="3.5" fill="#0b0f14" />
          <rect x="18" y="16" width="28" height="7" rx="3.5" fill="#0b0f14" />
          <rect x="18" y="28.5" width="20" height="7" rx="3.5" fill="#f4701f" />
          <rect x="18" y="41" width="28" height="7" rx="3.5" fill="#0b0f14" />
        </svg>
        <div style={{ fontSize: 44, fontWeight: 700 }}>InvoiceTrack</div>
      </div>
      <div style={{ fontSize: 84, fontWeight: 700, marginTop: 56, lineHeight: 1.08 }}>
        Send the invoice. Know when it is paid.
      </div>
      <div style={{ fontSize: 32, marginTop: 32, color: '#2dd4bf' }}>
        Invoicing and payment tracking for freelancers
      </div>
    </div>,
    size,
  );
}
