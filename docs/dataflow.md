# Session 7: the speed layer on Dataflow

## What the pipeline does
- Read Kafka (ocean events) and Read Pub/Sub (air events), merged into one stream.
- Archive every raw message, exactly as it arrived, to gs://<project>-raw/events/.
- Parse: drop broken or incomplete messages instead of crashing (parse_event returns None).
- Timestamp each event by its own event_time, so windows follow when things happened.
- Deduplicate on event_id (carriers resend events), then write each good event once to freight.live_events.
- Count DEPARTED events per port in 5-minute event-time windows into freight.departures_by_port.

## Freshness
Nordic Home's freshness target is 1 hour. Measured:
```
+--------------+----------------+
| rows_in_live | seconds_behind |
+--------------+----------------+
|         3727 |              4 |
+--------------+----------------+
```
That is seconds to minutes behind, far inside the 1-hour target.

## One thing I would change
For Nordic Home I would not keep an always-on Dataflow job: the target is 1 hour and the budget is $45 per month, and a streaming worker bills every hour. A Pub/Sub BigQuery subscription (as in session 6) or a scheduled batch job every 15-30 minutes would meet the target for a fraction of the cost. Dataflow becomes worth it only if the target tightens to minutes or needs windowed aggregates in real time.
