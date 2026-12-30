# Reporting a correction

Open an issue with the experiment ID, Git commit, operating system, MATLAB release, execution mode, command, expected result and actual result. For timing reports, include the requested step, model duration, timestamp span, interval count and clock source. Remove host paths, license details and account information from attachments.

Keep new captures separate from the published records. Store generated output under results and report unsuccessful captures. Do not mix the RT execution channel from one trial with timestamps from another.

Run `python Audit/verify.py` and `python Audit/validate.py` in a clean checkout before proposing a correction. For changes to numerical evidence, explain the source, retain the earlier observation and justify each changed checksum. Do not assign new authors or grant new reuse rights on behalf of others.
