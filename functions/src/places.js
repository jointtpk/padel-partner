import { GoogleAuth } from 'google-auth-library';
import { fail, rateLimit, text } from './shared.js';

// Signs in as the server itself, so there is no API key to leak or restrict.
const auth = new GoogleAuth({ scopes: 'https://www.googleapis.com/auth/cloud-platform' });
const HOUR = 3600e3;

export async function googleRequest(options) {
  const client = await auth.getClient();
  return (await client.request({ timeout: 8000, ...options })).data;
}

async function ask(request, options) {
  try {
    return await request(options);
  } catch (e) {
    const status = e.response?.status ?? e.status;
    if (status === 404) fail('not-found', 'That place is no longer on Google Maps.');
    console.error('Google Places failed:', status, e.message);
    fail('unavailable', "Couldn't search Google Maps. Try again.");
  }
}

/** Groups one search's keystrokes with its final pick, which Google bills together. */
function sessionToken(value) {
  if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{8,36}$/.test(value)) {
    fail('invalid-argument', 'Invalid search session.');
  }
  return value;
}

const coordinate = (value, max) =>
  (typeof value === 'number' && Math.abs(value) <= max ? value : null);

/** Suggestions in Pakistan for what has been typed so far, nearest to lat/lng first. */
export async function searchPlaces({ db, now, request = googleRequest }, uid, data) {
  const input = text(data.input, 100, 'search').trim();
  const session = sessionToken(data.session);
  if (input.length < 3) return { places: [] };
  const latitude = coordinate(data.lat, 90);
  const longitude = coordinate(data.lng, 180);
  // Caps the Google bill, per player and in total.
  await rateLimit(db, `places:${uid}`, 200, HOUR, now);
  await rateLimit(db, 'places:all', 3000, HOUR, now);

  const found = await ask(request, {
    url: 'https://places.googleapis.com/v1/places:autocomplete',
    method: 'POST',
    headers: {
      'X-Goog-FieldMask': 'suggestions.placePrediction.placeId,'
        + 'suggestions.placePrediction.text.text,'
        + 'suggestions.placePrediction.structuredFormat.mainText.text,'
        + 'suggestions.placePrediction.structuredFormat.secondaryText.text',
    },
    data: {
      input,
      sessionToken: session,
      includedRegionCodes: ['pk'],
      languageCode: 'en',
      ...(latitude !== null && longitude !== null && {
        locationBias: { circle: { center: { latitude, longitude }, radius: 50000 } },
      }),
    },
  });
  return {
    places: (found.suggestions ?? []).map((s) => s.placePrediction).filter((p) => p?.placeId)
      .map((p) => ({
        id: p.placeId,
        name: p.structuredFormat?.mainText?.text ?? p.text?.text ?? '',
        address: p.structuredFormat?.secondaryText?.text ?? '',
      })),
  };
}

/** Where a suggestion is. Ends the search session. */
export async function placeLocation({ db, now, request = googleRequest }, uid, data) {
  const session = sessionToken(data.session);
  if (typeof data.id !== 'string' || !/^[A-Za-z0-9_-]{1,500}$/.test(data.id)) {
    fail('invalid-argument', 'Invalid place.');
  }
  await rateLimit(db, `place:${uid}`, 60, HOUR, now);
  await rateLimit(db, 'place:all', 1000, HOUR, now);
  const place = await ask(request, {
    url: `https://places.googleapis.com/v1/places/${data.id}?sessionToken=${session}`,
    headers: { 'X-Goog-FieldMask': 'location' },
  });
  if (!place.location) fail('not-found', 'That place has no location on Google Maps.');
  return { lat: place.location.latitude, lng: place.location.longitude };
}
