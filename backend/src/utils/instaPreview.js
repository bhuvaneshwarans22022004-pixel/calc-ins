const axios = require('axios');
const cheerio = require('cheerio');

const INSTA_URL_REGEX = /(https?:\/\/(?:www\.)?instagram\.com\/(?:p|reel|tv|stories)\/([^/?#&]+))/i;

function extractInstaUrl(text) {
  if (!text) return null;
  const match = text.match(INSTA_URL_REGEX);
  return match ? match[1] : null;
}

async function fetchInstaMetadata(url) {
  try {
    // Attempt 1: Instagram public oEmbed endpoint
    try {
      const oembedRes = await axios.get(`https://api.instagram.com/oembed/?url=${encodeURIComponent(url)}`, {
        timeout: 4000,
        headers: {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36'
        }
      });
      if (oembedRes.data) {
        return {
          url,
          title: oembedRes.data.title || 'Instagram Post',
          author: oembedRes.data.author_name || 'Instagram User',
          thumbnail: oembedRes.data.thumbnail_url || '',
        };
      }
    } catch (_) {
      // Fallback to cheerio scrape or heuristic
    }

    // Attempt 2: Fetch and scrape Open Graph tags
    const pageRes = await axios.get(url, {
      timeout: 5000,
      headers: {
        'User-Agent': 'Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)',
        'Accept-Language': 'en-US,en;q=0.9',
      },
    });

    const $ = cheerio.load(pageRes.data);
    const title = $('meta[property="og:title"]').attr('content') || $('title').text() || 'Instagram Content';
    const thumbnail = $('meta[property="og:image"]').attr('content') || '';
    const authorMatch = title.match(/@([a-zA-Z0-9._]+)/);
    const author = authorMatch ? `@${authorMatch[1]}` : 'Instagram';

    return {
      url,
      title: title.trim(),
      author,
      thumbnail,
    };
  } catch (error) {
    // Return structured fallback so app still shows rich card
    const parts = url.split('/').filter(Boolean);
    const type = url.includes('/reel/') ? 'Reel' : 'Post';
    return {
      url,
      title: `Instagram ${type}`,
      author: 'Instagram',
      thumbnail: '',
    };
  }
}

module.exports = {
  INSTA_URL_REGEX,
  extractInstaUrl,
  fetchInstaMetadata,
};

