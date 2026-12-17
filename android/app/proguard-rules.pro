
-keep class com.dabaitu.clash.models.** { *; }

-keep class com.dabaitu.clash.service.models.** { *; }

# Gson serializes the observation and its run identity by field name.
-keep class com.dabaitu.clash.ServiceStateMachine$Observation { *; }
-keep class com.dabaitu.clash.common.RunId { *; }
