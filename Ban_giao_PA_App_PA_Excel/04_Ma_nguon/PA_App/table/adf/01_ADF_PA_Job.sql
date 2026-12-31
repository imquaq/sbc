IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO

IF OBJECT_ID(N'ADF.PA_JOB') IS NOT NULL
    DROP TABLE ADF.PA_JOB;
GO
CREATE TABLE ADF.PA_JOB
(
    JOB_ID               INT             NOT NULL,
    JOB_NAME             NVARCHAR(100)   NOT NULL,
    JOB_DESC             NVARCHAR(500)   NULL,
    STAGE_GROUP          NVARCHAR(10)    NOT NULL,
    JOB_TYPE             NVARCHAR(20)    NOT NULL,
    JOB_ORDER            INT             NOT NULL,
    SRC_QUERY            NVARCHAR(MAX)   NULL,
    SRC_TABLE            NVARCHAR(128)   NULL,
    SRC_TYPE             NVARCHAR(20)    NULL,
    SRC_PATH             NVARCHAR(500)   NULL,
    SRC_FILE             NVARCHAR(260)   NULL,
    SRC_SHEET            NVARCHAR(100)   NULL,
    SRC_START_CELL       NVARCHAR(10)    NULL,
    TGT_TABLE            NVARCHAR(128)   NOT NULL,
    DAYS_BACK            INT             NULL,
    DAYS_FORWARD         INT             NULL,
    MONTHS_BACK          INT             NULL,
    RUN_DAYS_OF_MONTH    NVARCHAR(100)   NULL,
    MAX_RUNS_PER_DAY     INT             NULL,
    IS_ACTIVE_FLG        BIT             NOT NULL,
    UPDATED_AT           DATETIME2(0)    NOT NULL,
    LOADED_FILE_KEY      NVARCHAR(1000)  NULL,
    LOADED_AT            DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
