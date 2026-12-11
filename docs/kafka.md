# Session 5: Kafka on GKE

## Topic while broker 1 was down
```
Topic: ocean-events	TopicId: qe4XOungS-yQdAwgzJOyow	PartitionCount: 3	ReplicationFactor: 3	Configs: min.insync.replicas=2,retention.ms=2592000000
	Topic: ocean-events	Partition: 0	Leader: 0	Replicas: 0,1,2	Isr: 0,2	Elr: 	LastKnownElr: 
	Topic: ocean-events	Partition: 1	Leader: 2	Replicas: 1,2,0	Isr: 2,0	Elr: 	LastKnownElr: 
	Topic: ocean-events	Partition: 2	Leader: 2	Replicas: 2,0,1	Isr: 2,0	Elr: 	LastKnownElr: 
```

## ops-dashboard before the reset
```

GROUP           TOPIC           PARTITION  CURRENT-OFFSET  LOG-END-OFFSET  LAG             CONSUMER-ID     HOST            CLIENT-ID
ops-dashboard   ocean-events    0          0               86              86              -               -               -
ops-dashboard   ocean-events    1          0               109             109             -               -               -
ops-dashboard   ocean-events    2          50              73              23              -               -               -
```

## ops-dashboard after --reset-offsets --to-earliest
```

GROUP           TOPIC           PARTITION  CURRENT-OFFSET  LOG-END-OFFSET  LAG             CONSUMER-ID     HOST            CLIENT-ID
ops-dashboard   ocean-events    0          0               218             218             -               -               -
ops-dashboard   ocean-events    1          0               251             251             -               -               -
ops-dashboard   ocean-events    2          0               216             216             -               -               -
```

## Which partition did my shipment land on?
All five events for LIVE-SHP06-000046 (BOOKED to ARRIVED) landed on partition 0. The shipment ID is the message key, and Kafka picks the partition from a hash of the key, so all events of one shipment go to the same partition and stay in order. Across partitions there is no ordering.

## What happened when the broker died?
Broker 1 dropped out of the ISR of every partition and partition 1 got a new leader (broker 2). The producer kept writing (420 to 500 events) because replication factor is 3 and min.insync.replicas is 2, so two in-sync copies were still enough. The operator recreated the pod in about 20 seconds and it rejoined the ISR without manual steps.
