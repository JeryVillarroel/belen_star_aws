'use strict';
// Traduce al inglés (UPDATE) los casos y avistamientos con seedTag y fija country 'US'.
// Uso: NODE_PATH=... node translate-test-cases-en.js
// Las funciones de mapeo (translateCase / translateSighting) son puras e idempotentes y no tocan AWS.
const TAG = 'test-data-usa-2026';
const COUNTRY = 'US';
const G = { Masculino: 'Male', Femenino: 'Female' };
const CASES = {
  'Michael Anderson': { nationality: 'American', languages: ['English'], build: 'Athletic', hair: 'Short brown', skinTone: 'Fair', facialFeatures: 'Short beard', marks: ['Anchor tattoo on left forearm'], clothing: 'Navy blue jacket, jeans and white sneakers', circumstances: 'Left work and never made it home.' },
  'Jennifer Martinez': { nationality: 'American', languages: ['English', 'Spanish'], build: 'Slim', hair: 'Long black', skinTone: 'Tan', marks: ['Small scar above the right eyebrow'], clothing: 'Green dress, sandals and a black handbag', circumstances: 'Stopped answering messages after a job interview.' },
  'Robert Thompson': { nationality: 'American', languages: ['English'], build: 'Stocky', hair: 'Gray', skinTone: 'Fair', facialFeatures: 'Thick-framed glasses', marks: [], clothing: 'Beige coat, gray wool cap and a cane', circumstances: 'Person with early-stage Alzheimer\'s; went out for a walk and did not return.', med: { medicationDetails: 'Daily blood pressure medication', cognitiveConditions: 'Early-stage Alzheimer\'s' } },
  'Emily Johnson': { nationality: 'American', languages: ['English'], build: 'Average', hair: 'Wavy blonde', skinTone: 'Fair', marks: ['Nose piercing', 'Moon tattoo on wrist'], clothing: 'Red hoodie, black leggings and a gray backpack', circumstances: 'College student who did not return to her residence after evening classes.' },
  'David Wilson': { nationality: 'American', languages: ['English'], build: 'Average', hair: 'Dark blond', skinTone: 'Fair', facialFeatures: 'Mustache', marks: ['Scar on right hand'], clothing: 'Plaid shirt, khaki pants and work boots', circumstances: 'Truck driver; his vehicle was found at a service station without him.' },
};
const S = {
  'Grand Central Terminal, New York, NY': 'Man in a navy blue jacket sitting in the main concourse, looked disoriented.',
  'Times Square, New York, NY': 'Saw him buying water; matches the description of the beard and the tattoo.',
  '30th Street Station, Philadelphia, PA': 'Similar-looking person got off an Amtrak train and walked toward the east exit.',
  'Santa Monica Pier, Santa Monica, CA': 'Woman in a green dress walking alone on the pier at sunset.',
  'Hollywood Blvd & Highland Ave, Los Angeles, CA': 'Looked like her; carried a black handbag and was talking on a pay phone.',
  'Santa Fe Depot, San Diego, CA': 'A young woman who looked similar bought a train ticket heading north.',
  'Long Beach Transit Mall, Long Beach, CA': 'Woman with a scar on her eyebrow asking a bus driver for directions.',
  'Navy Pier, Chicago, IL': 'Elderly man with a cane and a gray cap asked how to get back home.',
  "O'Hare International Airport, Chicago, IL": 'Older man sitting in Terminal 2 with no luggage.',
  'Evanston Public Library, Evanston, IL': 'Looked very much like the photo; library staff attended to him.',
  'Hermann Park, Houston, TX': 'Young woman in a red hoodie and gray backpack sitting on a bench.',
  'Downtown Austin Greyhound Station, Austin, TX': 'A girl with a nose piercing boarded a bus.',
  'The Alamo, San Antonio, TX': 'I think I saw her with a gray backpack near the Riverwalk.',
  'Mesa Riverview, Mesa, AZ': 'Man in a plaid shirt with a mustache buying fast food.',
  'Flagstaff Visitor Center, Flagstaff, AZ': 'Similar-looking person asked about buses to Nevada.',
  'Fremont Street, Las Vegas, NV': 'Saw him walking in work boots; he avoided eye contact.',
};

/**
 * Pura e idempotente: devuelve { person, physical, disappearance, medical, country }
 * o null (tras registrar con logger) si el nombre no está en el diccionario.
 */
function translateCase(caseItem, dictionary = CASES, logger = console.log) {
  const name = caseItem && caseItem.person && caseItem.person.fullName;
  const t = dictionary[name];
  if (!t) { logger('skip', name); return null; }
  const person = { ...caseItem.person, gender: G[caseItem.person.gender] || caseItem.person.gender, nationality: t.nationality, languages: t.languages };
  const physical = { ...caseItem.physical, build: t.build, hair: t.hair, skinTone: t.skinTone, distinguishingMarks: t.marks };
  if (t.facialFeatures) physical.facialFeatures = t.facialFeatures;
  const disappearance = { ...caseItem.disappearance, clothing: t.clothing, circumstances: t.circumstances };
  const medical = { ...caseItem.medical, ...(t.med || {}) };
  return { person, physical, disappearance, medical, country: COUNTRY };
}

/**
 * Pura e idempotente: devuelve { location, description, reporter } o null (con log)
 * si la dirección no está en el diccionario.
 */
function translateSighting(sighting, dictionary = S, logger = console.log) {
  const address = sighting && sighting.location && sighting.location.address;
  const description = dictionary[address];
  if (!description) { logger('skip sighting', address); return null; }
  const reporter = { ...sighting.reporter, name: ((sighting.reporter && sighting.reporter.name) || '').replace('Testigo', 'Witness') };
  return { location: sighting.location, description, reporter };
}

module.exports = { translateCase, translateSighting, CASES, S, TAG, COUNTRY };

if (require.main === module) {
  const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
  const { DynamoDBDocumentClient, ScanCommand, UpdateCommand } = require('@aws-sdk/lib-dynamodb');
  const doc = DynamoDBDocumentClient.from(new DynamoDBClient({ region: 'us-east-1' }), { marshallOptions: { removeUndefinedValues: true } });
  (async () => {
    const cases = (await doc.send(new ScanCommand({ TableName: 'belen-star-cases', FilterExpression: 'seedTag = :t', ExpressionAttributeValues: { ':t': TAG } }))).Items;
    for (const c of cases) {
      const r = translateCase(c);
      if (!r) continue;
      await doc.send(new UpdateCommand({ TableName: 'belen-star-cases', Key: { caseId: c.caseId },
        UpdateExpression: 'SET person = :p, physical = :ph, disappearance = :d, medical = :m, country = :c',
        ExpressionAttributeValues: { ':p': r.person, ':ph': r.physical, ':d': r.disappearance, ':m': r.medical, ':c': r.country } }));
      console.log('case', c.person.fullName);
    }
    const sightings = (await doc.send(new ScanCommand({ TableName: 'belen-star-sightings', FilterExpression: 'seedTag = :t', ExpressionAttributeValues: { ':t': TAG } }))).Items;
    for (const s of sightings) {
      const r = translateSighting(s);
      if (!r) continue;
      await doc.send(new UpdateCommand({ TableName: 'belen-star-sightings', Key: { sightingId: s.sightingId },
        UpdateExpression: 'SET description = :d, reporter.#n = :n', ExpressionAttributeNames: { '#n': 'name' },
        ExpressionAttributeValues: { ':d': r.description, ':n': r.reporter.name } }));
    }
    console.log('sightings', sightings.length);
    const hist = (await doc.send(new ScanCommand({ TableName: 'belen-star-history', FilterExpression: 'note = :n', ExpressionAttributeValues: { ':n': 'Caso en investigación (datos de prueba)' } }))).Items;
    for (const h of hist) await doc.send(new UpdateCommand({ TableName: 'belen-star-history', Key: { caseId: h.caseId, ts: h.ts }, UpdateExpression: 'SET note = :n', ExpressionAttributeValues: { ':n': 'Case under investigation (test data)' } }));
    console.log('history', hist.length);
  })().catch((e) => { console.error(e); process.exit(1); });
}
