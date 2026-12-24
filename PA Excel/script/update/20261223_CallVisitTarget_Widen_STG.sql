/* Nới cột STG để chứa được dòng tiêu đề Excel dài (pipeline copy cả dòng tiêu đề). Không ảnh hưởng DWH. */
ALTER TABLE STG.PA_EXC_CALL_VISIT_TARGET_FS ALTER COLUMN ExcludedWorkDays NVARCHAR(500) NULL;
GO
