/* =====================================================================
   Case     : Airbnb · Booking trends, host performance and guest feedback
   Author   : Hriday Pratim Barman
   Database : PostgreSQL (pgAdmin) · database Airbnb_Analysis
   Data     : listings (419 rows), calendar (155,490 rows), reviews (24,752 rows)
              One local market (listing names point to Albany, NY); results describe this sample only.

   Notes on the data
     - Long listing IDs (18-19 digits) were rounded when the files were saved
       (e.g. 1010000000000000000 stands for 7 different listings).
       The full, unique ID is still inside listing_url, so it is used as the key.
     - reviews.listing_id is rounded to 6 significant digits: every review
       matches exactly one listing after rounding the true ID the same way.
     - calendar.listing_id is rounded to 3 significant digits: a calendar block
       can be tied to one listing only when no other listing shares that
       rounded ID. 258 of 419 listings meet this rule; calendar questions
       (Q4, Q5) use these 258 listings.
     - listings has no price column; nightly prices are the listed prices in calendar.price,
       not prices actually paid.
     - calendar.available = 'f' means the night was unavailable: booked by a guest OR blocked
       by the host. The data cannot separate the two, so "occupancy" below means the share of
       unavailable nights.
     - Dates are written DD/MM/YY; prices are text such as $1,050.00.
   ===================================================================== */


/* ---------------------------------------------------------------------
   SETUP
   --------------------------------------------------------------------- */

-- Setup 1. Create the database (run this step on its own, then connect to Airbnb_Analysis)
CREATE DATABASE "Airbnb_Analysis";


-- Setup 2. Raw tables, matching the CSV files exactly (text where the file format needs cleaning)
DROP TABLE IF EXISTS reviews, calendar, listings, reviews_raw, calendar_raw, listings_raw;

CREATE TABLE listings_raw (
    id                         TEXT,
    listing_url                TEXT,
    name                       TEXT,
    description                TEXT,
    host_id                    BIGINT,
    host_name                  TEXT,
    host_since                 TEXT,
    host_location              TEXT,
    host_response_time         TEXT,
    host_response_rate         TEXT,
    host_acceptance_rate       TEXT,
    host_is_superhost          TEXT,
    host_listings_count        INT,
    host_total_listings_count  INT,
    host_verifications         TEXT,
    property_type              TEXT,
    room_type                  TEXT,
    accommodates               INT,
    bathrooms                  DECIMAL(3,1),
    bathrooms_text             TEXT,
    bedrooms                   DECIMAL(3,1),
    beds                       DECIMAL(3,1),
    number_of_reviews          INT,
    review_scores_rating       DECIMAL(3,2)
);

CREATE TABLE calendar_raw (
    listing_id      TEXT,
    date            TEXT,
    available       TEXT,
    price           TEXT,
    minimum_nights  INT,
    maximum_nights  INT
);

CREATE TABLE reviews_raw (
    listing_id      TEXT,
    id              TEXT,
    date            TEXT,
    reviewer_id     BIGINT,
    reviewer_name   TEXT,
    comments        TEXT
);


-- Setup 3. Import the CSVs (pgAdmin: right-click each table > Import/Export, Format csv, Header on)
-- \copy listings_raw FROM 'listings - 2 SQL.csv' WITH (FORMAT csv, HEADER true);
-- \copy calendar_raw FROM 'calendar - 1 SQL.csv' WITH (FORMAT csv, HEADER true);
-- \copy reviews_raw  FROM 'reviews - 3 SQL.csv'  WITH (FORMAT csv, HEADER true);


-- Setup 4. Check: row counts, and how many listing IDs are unique
SELECT (SELECT COUNT(*) FROM listings_raw)                              AS listing_rows,
       (SELECT COUNT(DISTINCT id) FROM listings_raw)                    AS distinct_id_in_file,
       (SELECT COUNT(DISTINCT SUBSTRING(listing_url FROM 'rooms/([0-9]+)'))
          FROM listings_raw)                                            AS distinct_id_in_url,
       (SELECT COUNT(*) FROM calendar_raw)                              AS calendar_rows,
       (SELECT COUNT(*) FROM reviews_raw)                               AS review_rows;


-- Setup 5. Clean listings table: true ID from listing_url, plus the rounded keys used by the other files
CREATE TABLE listings AS
SELECT SUBSTRING(listing_url FROM 'rooms/([0-9]+)')::BIGINT             AS id,
       id                                                               AS calendar_key,
       CASE WHEN LENGTH(SUBSTRING(listing_url FROM 'rooms/([0-9]+)')) <= 10
            THEN SUBSTRING(listing_url FROM 'rooms/([0-9]+)')::NUMERIC
            ELSE ROUND(SUBSTRING(listing_url FROM 'rooms/([0-9]+)')::NUMERIC,
                       6 - LENGTH(SUBSTRING(listing_url FROM 'rooms/([0-9]+)')))
       END                                                              AS review_key,
       name, host_id, host_name, property_type, room_type, accommodates,
       number_of_reviews, review_scores_rating
FROM   listings_raw;

ALTER TABLE listings ADD PRIMARY KEY (id);


-- Setup 6. Clean calendar table: real dates, true/false availability, numeric price,
--          linked to a listing only where the rounded ID belongs to one listing
CREATE TABLE calendar AS
WITH single_key AS (
    SELECT calendar_key
    FROM   listings
    GROUP  BY calendar_key
    HAVING COUNT(*) = 1
)
SELECT l.id                                                             AS listing_id,
       TO_DATE(c.date, 'DD/MM/YY')                                      AS date,
       (c.available = 't')                                              AS available,
       REPLACE(REPLACE(c.price, '$', ''), ',', '')::NUMERIC(10,2)       AS price
FROM   calendar_raw c
JOIN   single_key  s ON s.calendar_key = c.listing_id
JOIN   listings    l ON l.calendar_key = c.listing_id
WHERE  c.listing_id IN (SELECT listing_id FROM calendar_raw
                        GROUP BY listing_id HAVING COUNT(*) = 365);


-- Setup 7. Clean reviews table: real dates, linked to the true listing ID
CREATE TABLE reviews AS
SELECT l.id                                                             AS listing_id,
       r.id                                                             AS review_id,
       TO_DATE(r.date, 'DD/MM/YY')                                      AS date,
       r.reviewer_id,
       r.reviewer_name,
       r.comments
FROM   reviews_raw r
JOIN   listings    l ON l.review_key = r.listing_id::NUMERIC;


-- Setup 8. Check the clean tables: every review linked, and calendar coverage
SELECT (SELECT COUNT(*) FROM listings)                                  AS listings,
       (SELECT COUNT(*) FROM reviews)                                   AS reviews_linked,
       (SELECT COUNT(*) FROM reviews_raw)                               AS reviews_in_file,
       (SELECT COUNT(DISTINCT listing_id) FROM calendar)                AS listings_with_calendar,
       (SELECT COUNT(*) FROM calendar)                                  AS calendar_days,
       (SELECT MIN(date) FROM calendar)                                 AS calendar_from,
       (SELECT MAX(date) FROM calendar)                                 AS calendar_to;


/* ---------------------------------------------------------------------
   QUESTION 1 : PROPERTY DIVERSITY
   --------------------------------------------------------------------- */

-- Q1a. Total number of listings and unique property types
SELECT COUNT(*)                       AS total_listings,
       COUNT(DISTINCT property_type)  AS unique_property_types
FROM   listings;


-- Q1b. Top 5 most common property types (WITH TIES keeps every type level with 5th place)
SELECT property_type,
       COUNT(*)                                            AS listings,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)  AS pct_of_listings
FROM   listings
GROUP  BY property_type
ORDER  BY listings DESC
FETCH  FIRST 5 ROWS WITH TIES;


-- Q1c. Underserved property types (fewer than 3 listings each)
SELECT property_type,
       COUNT(*) AS listings
FROM   listings
GROUP  BY property_type
HAVING COUNT(*) < 3
ORDER  BY listings, property_type;


/* ---------------------------------------------------------------------
   QUESTION 2 : GUEST RATINGS
   --------------------------------------------------------------------- */

-- Q2a. Average review score across all rated listings
SELECT COUNT(review_scores_rating)               AS rated_listings,
       COUNT(*) - COUNT(review_scores_rating)    AS unrated_listings,
       ROUND(AVG(review_scores_rating), 2)       AS avg_review_score
FROM   listings;


-- Q2b. Top 10 listings by review score (ties broken by number of reviews)
SELECT id,
       name,
       property_type,
       review_scores_rating,
       number_of_reviews
FROM   listings
WHERE  review_scores_rating IS NOT NULL
ORDER  BY review_scores_rating DESC, number_of_reviews DESC
LIMIT  10;


-- Q2c. How many listings share the top score of 5.00?
SELECT COUNT(*) AS listings_with_perfect_score
FROM   listings
WHERE  review_scores_rating = 5.00;


-- Q2d. Number of listings with a review score below 4.0
SELECT COUNT(*) AS listings_below_4
FROM   listings
WHERE  review_scores_rating < 4.0;


/* ---------------------------------------------------------------------
   QUESTION 3 : HOST ENGAGEMENT
   --------------------------------------------------------------------- */

-- Q3a. Hosts managing more than 3 listings
SELECT host_id,
       host_name,
       COUNT(*) AS listings
FROM   listings
GROUP  BY host_id, host_name
HAVING COUNT(*) > 3
ORDER  BY listings DESC;


-- Q3b. Average review score for each host across their listings
SELECT host_id,
       host_name,
       COUNT(*)                                  AS listings,
       COUNT(review_scores_rating)               AS rated_listings,
       ROUND(AVG(review_scores_rating), 2)       AS avg_review_score
FROM   listings
GROUP  BY host_id, host_name
ORDER  BY listings DESC, avg_review_score DESC NULLS LAST;


-- Q3c. Hosts with at least 2 listings and an average review score below 4.0
SELECT host_id,
       host_name,
       COUNT(*)                                  AS listings,
       ROUND(AVG(review_scores_rating), 2)       AS avg_review_score
FROM   listings
GROUP  BY host_id, host_name
HAVING COUNT(*) >= 2
   AND AVG(review_scores_rating) < 4.0
ORDER  BY avg_review_score;


/* ---------------------------------------------------------------------
   QUESTION 4 : BOOKING TRENDS (JANUARY 2024)
   Occupancy rate = unavailable nights (booked or host-blocked) / nights in the calendar
   --------------------------------------------------------------------- */

-- Q4a. Occupancy rate for each listing in January 2024
SELECT c.listing_id,
       l.name,
       COUNT(*)                                                         AS nights_in_calendar,
       SUM(CASE WHEN NOT c.available THEN 1 ELSE 0 END)                 AS nights_unavailable,
       ROUND(100.0 * SUM(CASE WHEN NOT c.available THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                             AS occupancy_rate_pct
FROM   calendar c
JOIN   listings l ON l.id = c.listing_id
WHERE  c.date BETWEEN '2024-01-01' AND '2024-01-31'
GROUP  BY c.listing_id, l.name
ORDER  BY occupancy_rate_pct DESC, c.listing_id;


-- Q4b. Top 5 listings by occupancy rate in January 2024 (ties at the same rate broken by number of reviews)
SELECT c.listing_id,
       l.name,
       l.property_type,
       l.number_of_reviews,
       ROUND(100.0 * SUM(CASE WHEN NOT c.available THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                             AS occupancy_rate_pct
FROM   calendar c
JOIN   listings l ON l.id = c.listing_id
WHERE  c.date BETWEEN '2024-01-01' AND '2024-01-31'
GROUP  BY c.listing_id, l.name, l.property_type, l.number_of_reviews
ORDER  BY occupancy_rate_pct DESC, l.number_of_reviews DESC
LIMIT  5;


-- Q4c. Summary: listings unavailable all month, partly unavailable, or available all month in January 2024
WITH jan AS (
    SELECT listing_id,
           SUM(CASE WHEN NOT available THEN 1 ELSE 0 END) AS nights_unavailable,
           COUNT(*)                                       AS nights
    FROM   calendar
    WHERE  date BETWEEN '2024-01-01' AND '2024-01-31'
    GROUP  BY listing_id
)
SELECT CASE WHEN nights_unavailable = nights THEN '1. Unavailable all month (100%)'
            WHEN nights_unavailable = 0      THEN '3. Available all month (0%)'
            ELSE                                  '2. Partly unavailable' END AS occupancy_group,
       COUNT(*)                                                        AS listings,
       ROUND(AVG(100.0 * nights_unavailable / nights), 2)              AS avg_occupancy_pct
FROM   jan
GROUP  BY 1
ORDER  BY 1;


-- Q4d. Listings not booked at all in January 2024 (no unavailable night: available all month)
SELECT c.listing_id,
       l.name,
       l.property_type
FROM   calendar c
JOIN   listings l ON l.id = c.listing_id
WHERE  c.date BETWEEN '2024-01-01' AND '2024-01-31'
GROUP  BY c.listing_id, l.name, l.property_type
HAVING SUM(CASE WHEN NOT c.available THEN 1 ELSE 0 END) = 0
ORDER  BY l.property_type, l.name;


-- Q4e. Overall occupancy in January 2024 across all listings with a calendar
SELECT COUNT(DISTINCT listing_id)                                      AS listings,
       SUM(CASE WHEN NOT available THEN 1 ELSE 0 END)                  AS nights_unavailable,
       COUNT(*)                                                        AS nights_in_calendar,
       ROUND(100.0 * SUM(CASE WHEN NOT available THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                            AS overall_occupancy_pct
FROM   calendar
WHERE  date BETWEEN '2024-01-01' AND '2024-01-31';


-- Q4f. Check: listings unavailable on every one of the 365 calendar days (pattern consistent with a host block)
SELECT COUNT(*) AS listings_closed_all_year
FROM  (SELECT listing_id
       FROM   calendar
       GROUP  BY listing_id
       HAVING SUM(CASE WHEN NOT available THEN 1 ELSE 0 END) = COUNT(*)) t;


/* ---------------------------------------------------------------------
   QUESTION 5 : PRICING PATTERNS ACROSS PROPERTY TYPES
   Price per night of a listing = its average listed calendar price over the year (not prices paid)
   --------------------------------------------------------------------- */

-- Q5a. Average price per night for each property type
WITH listing_price AS (
    SELECT listing_id, AVG(price) AS avg_price
    FROM   calendar
    GROUP  BY listing_id
)
SELECT l.property_type,
       COUNT(*)                         AS listings_priced,
       ROUND(AVG(lp.avg_price), 2)      AS avg_listed_price
FROM   listing_price lp
JOIN   listings l ON l.id = lp.listing_id
GROUP  BY l.property_type
ORDER  BY avg_listed_price DESC;


-- Q5b. Top 5 listings with the highest average price per night, with property type
SELECT c.listing_id,
       l.name,
       l.property_type,
       ROUND(AVG(c.price), 2)           AS avg_listed_price
FROM   calendar c
JOIN   listings l ON l.id = c.listing_id
GROUP  BY c.listing_id, l.name, l.property_type
ORDER  BY avg_listed_price DESC
LIMIT  5;


-- Q5c. Property types with an average price below $150 per night
WITH listing_price AS (
    SELECT listing_id, AVG(price) AS avg_price
    FROM   calendar
    GROUP  BY listing_id
)
SELECT l.property_type,
       COUNT(*)                         AS listings_priced,
       ROUND(AVG(lp.avg_price), 2)      AS avg_listed_price
FROM   listing_price lp
JOIN   listings l ON l.id = lp.listing_id
GROUP  BY l.property_type
HAVING AVG(lp.avg_price) < 150
ORDER  BY avg_listed_price;


/* ---------------------------------------------------------------------
   QUESTION 6 : GUEST REVIEW INSIGHTS
   --------------------------------------------------------------------- */

-- Q6a. Top 10 reviewers by number of reviews (WITH TIES shows everyone level with 10th place)
SELECT reviewer_id,
       reviewer_name,
       COUNT(*)                         AS reviews_written,
       COUNT(DISTINCT listing_id)       AS listings_reviewed
FROM   reviews
GROUP  BY reviewer_id, reviewer_name
ORDER  BY reviews_written DESC
FETCH  FIRST 10 ROWS WITH TIES;


-- Q6b. Average number of reviews per listing (listings with no reviews count as 0)
SELECT COUNT(r.review_id)                                   AS total_reviews,
       COUNT(DISTINCT l.id)                                 AS listings,
       ROUND(COUNT(r.review_id)::NUMERIC / COUNT(DISTINCT l.id), 2)
                                                            AS avg_reviews_per_listing
FROM   listings l
LEFT   JOIN reviews r ON r.listing_id = l.id;


-- Q6c. Listings with no reviews in 2023
SELECT l.id,
       l.name,
       l.property_type,
       l.number_of_reviews                                  AS reviews_all_time
FROM   listings l
LEFT   JOIN reviews r
       ON  r.listing_id = l.id
       AND r.date BETWEEN '2023-01-01' AND '2023-12-31'
WHERE  r.review_id IS NULL
ORDER  BY l.number_of_reviews DESC, l.name;


-- Q6d. Count of listings with no reviews in 2023, split by whether they have any reviews at all
SELECT CASE WHEN l.number_of_reviews = 0 THEN 'Never reviewed'
            ELSE 'Reviewed before or after 2023' END       AS listing_group,
       COUNT(*)                                             AS listings
FROM   listings l
WHERE  NOT EXISTS (SELECT 1 FROM reviews r
                   WHERE r.listing_id = l.id
                     AND r.date BETWEEN '2023-01-01' AND '2023-12-31')
GROUP  BY 1
ORDER  BY 1;
