# Dear Gormint

I was frustrated with the bad roads in Bengaluru, so I built an app that bills the government for every pothole my bike hits.

I call it `Dear Gormint`. I mount my phone on the bike, hit Start Ride, and it keeps track of the jolts. One ride from Sarjapur Road to Indiranagar was 12.4 km. It recorded 42 jolts and came up with a bill of ₹2,453.

## Data and privacy

- No account or backend is used.
- Ride summaries are stored as JSON in Application Support.
- Full motion and location telemetry are streamed into per-ride CSV files.
- Sharing occurs only through an explicit iOS share sheet action.
- Deleting a ride deletes its summary and CSV directory.

## Motorcycle warning

Apple warns that prolonged high-amplitude motorcycle vibration may degrade some iPhone camera stabilization and autofocus systems. Use a vibration-dampening mount, understand the hardware risk, and avoid unnecessary prolonged exposure.