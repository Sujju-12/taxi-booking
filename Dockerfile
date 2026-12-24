FROM tomcat:8-jre8

LABEL maintainer="Vcube"

# Copy the application WAR with non-root ownership
COPY --chown=33:33 ./taxi-booking/target/taxi-booking-1.0.1.war /usr/local/tomcat/webapps/

# Configure Tomcat to serve the WAR directly, then prepare writable runtime directories
RUN sed -i 's/unpackWARs="true" autoDeploy="true"/unpackWARs="false" autoDeploy="false"/' /usr/local/tomcat/conf/server.xml \
    && mkdir -p /usr/local/tomcat/conf/Catalina/localhost \
    && chown -R 33:33 \
       /usr/local/tomcat/webapps \
       /usr/local/tomcat/logs \
       /usr/local/tomcat/temp \
       /usr/local/tomcat/work \
       /usr/local/tomcat/conf/Catalina

# Run Tomcat without root privileges
USER 33:33

EXPOSE 8080

# Check the deployed application context
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
    CMD curl -fsS http://127.0.0.1:8080/taxi-booking-1.0.1/ || exit 1

CMD ["catalina.sh", "run"]
