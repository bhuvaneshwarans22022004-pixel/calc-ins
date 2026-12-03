const express = require('express');
const multer = require('multer');
const path = require('path');
const fs = require('fs');

const router = express.Router();

const uploadDir = path.join(__dirname, '../../uploads');
if (!fs.existsSync(uploadDir)) {
  fs.mkdirSync(uploadDir, { recursive: true });
}

const storage = multer.diskStorage({
  destination: (req, file, cb) => {
    cb(null, uploadDir);
  },
  filename: (req, file, cb) => {
    const ext = path.extname(file.originalname) || '.jpg';
    const uniqueSuffix = Date.now() + '-' + Math.round(Math.random() * 1e9);
    cb(null, 'photo-' + uniqueSuffix + ext);
  },
});

const allowedExtensions = /\.(jpe?g|png|gif|webp|heic|heif|bmp)$/i;

const upload = multer({
  storage,
  limits: { fileSize: 25 * 1024 * 1024 }, // 25 MB max
  fileFilter: (req, file, cb) => {
    const hasImageExt = allowedExtensions.test(file.originalname || '');
    const mime = (file.mimetype || '').toLowerCase();
    const isImageMime = mime.startsWith('image/');
    // Dart's http.MultipartFile.fromPath defaults contentType to application/octet-stream
    const isOctetStreamWithImageExt = mime === 'application/octet-stream' && hasImageExt;

    if ((hasImageExt && (isImageMime || isOctetStreamWithImageExt)) || isImageMime) {
      cb(null, true);
    } else {
      cb(new Error('Only image files are allowed!'));
    }
  },
});

router.post('/', (req, res) => {
  upload.single('photo')(req, res, (err) => {
    if (err) {
      return res.status(400).json({ error: err.message || 'Image upload failed' });
    }
    if (!req.file) {
      return res.status(400).json({ error: 'No photo provided' });
    }

    const proto = (req.headers['x-forwarded-proto'] || req.protocol || 'http').split(',')[0].trim();
    const host = req.headers.host;
    const envBaseUrl = process.env.RENDER_EXTERNAL_URL || process.env.BASE_URL;
    const isLocalEnv =
      !envBaseUrl || envBaseUrl.includes('localhost') || envBaseUrl.includes('127.0.0.1');

    const baseUrl =
      !isLocalEnv
        ? envBaseUrl
        : host && !host.includes('localhost') && !host.includes('127.0.0.1')
        ? `${proto}://${host}`
        : envBaseUrl || `${proto}://${host}`;

    const fileUrl = `${baseUrl}/uploads/${req.file.filename}`;

    res.json({
      success: true,
      url: fileUrl,
      filename: req.file.filename,
      size: req.file.size,
    });
  });
});

module.exports = router;
