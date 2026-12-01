#!/bin/bash
set -e
echo "host replication all 172.28.0.0/16 scram-sha-256" >> "$PGDATA/pg_hba.conf"
