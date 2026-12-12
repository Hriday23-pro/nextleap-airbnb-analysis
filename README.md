# Airbnb Data Analysis | PostgreSQL

A NextLeap SQL case study exploring Airbnb listing diversity, host engagement, pricing, guest feedback, and calendar availability.

**Author:** Hriday Pratim Barman  
**Tools:** PostgreSQL, SQL, pgAdmin

## Project files

- [Analysis report (PDF)](Airbnb_Analysis_Report.pdf)
- [SQL queries](Airbnb_Analysis.sql)

## Questions explored

- Which property types are most common?
- How do guest ratings vary across listings and hosts?
- Which hosts manage multiple listings?
- What did the January 2024 calendar data show about listing availability?
- How do nightly prices differ by property type?
- Who submits the most reviews, and which listings lack 2023 reviews?

## Data and setup

The project uses the listings, calendar, and reviews tables described in the case brief. Download the source CSV files from the brief’s Google Drive link; they are not included here.

Create the tables in PostgreSQL using the schema from the case brief, import the CSV files through pgAdmin, then run the relevant queries in `Airbnb_Analysis.sql`. Check that imported column types and table grain match the SQL assumptions before running it.

## Important metric note

The calendar’s `available = false` flag means a night is unavailable. Calendar data alone cannot distinguish a guest booking from a host-blocked date, so the resulting January percentage is an **unavailable-night rate**, not confirmed occupancy or bookings. Interpret it accordingly.

The report and SQL are intended for learning and portfolio demonstration; results depend on the supplied dataset and its import/ID matching quality.
