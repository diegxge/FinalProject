# Railway report: summary of improvements (7 December 2026)

## Database
- Design review found two gaps: an inventory row could name a seat of another train, and a refund could be recorded for a ticket that was still paid.
- Four triggers close them and also stop refund records being edited (`06_integrity_guards.sql`). They were run on your live `railway_ticket_db` and added to `01_railway_build.sql`. No table or data was changed.
- Four new statements that must fail are in `07_guard_tests.sql`.

## Report (24 pages)
- New: system architecture, conceptual ER diagram (Chen notation), relational schema table, MySQL Workbench EER diagram, normalization with a table of deliberate redundancy, SQL queries and results, test summary table.
- New screenshots of tables, CREATE TABLE, INSERT, structure, foreign keys, triggers, queries and rejected statements. All are real Workbench output.
- Figures, tables and the outline were renumbered.

## Files
- `Railway_Database_Course_Report.docx` / `.pdf`
- `diagrams/` ER, EER and architecture diagrams (PNG and PDF)
- `railway_eer_model.mwb`, `railway_eer_diagram.png` / `.pdf`
- `screenshots/` screenshots used in the report (plus one uncropped capture)
- `00_schema_only.sql`, `06`, `07`, `08_report_queries.sql`, `model_input.sql`
- `backup_before_revision/` the previous report and build script

## Check before submitting
1. Cover and title block still say [School Name], [Your Name], [Your Student ID].
2. No official course template was found in the folder, so the existing chapter structure was kept. Compare with your template.
3. `railway_ticket_db_export.sql` was made before the new triggers. After importing it, run `06_integrity_guards.sql`.
4. The EER model was built from simplified definitions: it has no CHECK constraints and `segment_mask` is not marked as generated. `01_railway_build.sql` is the real definition.
5. The concurrency and locking tests ran on a separate Linux copy of the database, not on your laptop (the report says so). Performance timings were not re-run.
6. Direct SQL can still overwrite a seat mask or edit a ticket price or passenger. The report states this as a limitation.
7. Open the DOCX once in Word or WPS and check the page numbers in the outline; they were set from a different renderer.
8. The copy of the report in the Desktop folder `DATABASE FINAL PROJECTS` was not changed. Submit the one in this folder.
