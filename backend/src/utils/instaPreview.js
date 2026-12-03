const axios = require('axios');
const cheerio = require('cheerio');

const INSTA_URL_REGEX =
  /(https?:\/\/(?:www\.)?instagram\.com\/(?:p|reels?|tv|stories|share(?:\/(?:p|reel))?)\/[A-Za-z0-9._-]+(?:\/[A-Za-z0-9._-]+)?)/i;

function extractInstaUrl(text) {
  if (!text) return null;
  const match = text.match(INSTA_URL_REGEX);
  return match ? match[1] : null;
}

function isReelUrl(url = '') {
  return /instagram\.com\/(?:reels?|share\/reel)\//i.test(url);
}

async function fetchInstaMetadata(url) {
  let resolvedUrl = url;

  try {
    // Attempt 1: Instagram public oEmbed endpoint
    try {
      const oembedRes = await axios.get(
        `https://api.instagram.com/oembed/?url=${encodeURIComponent(url)}`,
        {
          timeout: 4000,
          headers: {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
          },
        }
      );
      if (oembedRes.data) {
        return {
          url: resolvedUrl,
          title: oembedRes.data.title || (isReelUrl(resolvedUrl) ? 'Instagram Reel' : 'Instagram Post'),
          author: oembedRes.data.author_name || 'Instagram User',
          thumbnail: oembedRes.data.thumbnail_url || '',
        };
      }
    } catch (_) {
      // Fallback to Open Graph scrape
    }

    // Attempt 2: Fetch and scrape Open Graph tags (follows /share/ redirects too)
    const pageRes = await axios.get(url, {
      timeout: 5000,
      maxRedirects: 5,
      headers: {
        'User-Agent': 'Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)',
        'Accept-Language': 'en-US,en;q=0.9',
      },
    });

    if (pageRes.request && pageRes.request.res && pageRes.request.res.responseUrl) {
      resolvedUrl = pageRes.request.res.responseUrl;
    }

    const $ = cheerio.load(pageRes.data);
    const title =
      $('meta[property="og:title"]').attr('content') ||
      $('title').text() ||
      (isReelUrl(resolvedUrl) ? 'Instagram Reel' : 'Instagram Content');
    const thumbnail = $('meta[property="og:image"]').attr('content') || '';
    const authorMatch = title.match(/@([a-zA-Z0-9._]+)/);
    const author = authorMatch ? `@${authorMatch[1]}` : 'Instagram';

    return {
      url: resolvedUrl,
      title: title.trim(),
      author,
      thumbnail,
    };
  } catch (error) {
    const type = isReelUrl(resolvedUrl) ? 'Reel' : 'Post';
    return {
      url: resolvedUrl,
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
