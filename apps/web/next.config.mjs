/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  transpilePackages: ['@invoicetrack/ui', '@invoicetrack/api-client'],
};

export default nextConfig;
