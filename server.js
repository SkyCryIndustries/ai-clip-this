const http = require('http');
const fs = require('fs');
const path = require('path');

const BUILD_DIR = path.join(__dirname, 'build', 'web');
const PORT = 8080;

const MIME_TYPES = {
  '.html': 'text/html',
  '.js': 'application/javascript',
  '.css': 'text/css',
  '.json': 'application/json',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.woff2': 'font/woff2',
  '.ttf': 'font/ttf',
  '.mp4': 'video/mp4',
};

const server = http.createServer((req, res) => {
  res.setHeader(
    'Cross-Origin-Opener-Policy',
    'same-origin'
  );

  res.setHeader(
    'Cross-Origin-Embedder-Policy',
    'require-corp'
  );

  res.setHeader(
    'Cross-Origin-Resource-Policy',
    'same-origin'
  );

  res.setHeader('X-Content-Type-Options', 'nosniff');

  let requestedPath = decodeURIComponent(
    new URL(req.url, 'http://localhost').pathname
  );

  let filePath = path.join(BUILD_DIR, requestedPath);

  if (!filePath.startsWith(BUILD_DIR)) {
    res.writeHead(403);
    return res.end('Forbidden');
  }

  if (!fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
    filePath = path.join(BUILD_DIR, 'index.html');
  }

  if (!fs.existsSync(filePath)) {
    res.writeHead(404);
    return res.end('Build Flutter introuvable. Lance flutter build web.');
  }

  const contentType =
    MIME_TYPES[path.extname(filePath)] || 'application/octet-stream';

  res.writeHead(200, {
    'Content-Type': contentType,
  });

  if (req.method === 'HEAD') {
    return res.end();
  }

  fs.createReadStream(filePath).pipe(res);
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`AI Clip This disponible sur le port ${PORT}`);
  console.log('COOP et COEP activés.');
});