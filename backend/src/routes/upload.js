const express = require('express');
const multer = require('multer');
const path = require('path');
const fs = require('fs');

const router = express.Router();

const uploadDir = path.join(__dirname, '../../uploads');
if (!fs.existsSync(uploadDir)) {
  fs.mkdirSync(uploadDir, { recursive: true });
}

const allowedImageExts = /\.(jpe?g|png|gif|webp|heic|heif|bmp)$/i;
const allowedVideoExts = /\.(mp4|mov|mkv|webm|3gp|avi|m4v)$/i;

const storage = multer.diskStorage({
  destination: (req, file, cb) => {
    cb(null, uploadDir);
  },
  filename: (req, file, cb) => {
    const ext = path.extname(file.originalname) || '.jpg';
    const isVideo =
      allowedVideoExts.test(ext) ||
      (file.mimetype || '').toLowerCase().startsWith('video/');
    const prefix = isVideo ? 'video-' : 'photo-';
    const uniqueSuffix = Date.now() + '-' + Math.round(Math.random() * 1e9);
    cb(null, prefix + uniqueSuffix + ext);
  },
});

const upload = multer({
  storage,
  limits: { fileSize: 100 * 1024 * 1024 }, // 100 MB max for videos/images
  fileFilter: (req, file, cb) => {
    const original = file.originalname || '';
    const hasImageExt = allowedImageExts.test(original);
    const hasVideoExt = allowedVideoExts.test(original);
    const mime = (file.mimetype || '').toLowerCase();
    const isImageMime = mime.startsWith('image/');
    const isVideoMime = mime.startsWith('video/');
    const isOctetStreamWithValidExt =
      mime === 'application/octet-stream' && (hasImageExt || hasVideoExt);

    if (
      (hasImageExt && (isImageMime || isOctetStreamWithValidExt)) ||
      (hasVideoExt && (isVideoMime || isOctetStreamWithValidExt)) ||
      isImageMime ||
      isVideoMime
    ) {
      cb(null, true);
    } else {
      cb(new Error('Only image and video files are allowed!'));
    }
  },
});

router.post('/', (req, res) => {
  upload.single('photo')(req, res, (err) => {
    if (err) {
      return res.status(400).json({ error: err.message || 'Media upload failed' });
    }
    if (!req.file) {
      return res.status(400).json({ error: 'No media file provided' });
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
    const isVideo =
      allowedVideoExts.test(req.file.originalname || req.file.filename) ||
      (req.file.mimetype || '').toLowerCase().startsWith('video/');

    res.json({
      success: true,
      url: fileUrl,
      mediaType: isVideo ? 'VIDEO' : 'IMAGE',
      filename: req.file.filename,
      size: req.file.size,
    });
  });
});

module.exports = router;
