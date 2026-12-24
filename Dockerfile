FROM tomcat:8-jre8

LABEL maintainer="Vcube"

# Copy the application WAR with non-root ownership
COPY --chown=33:33 ./taxi-booking/target/taxi-booking-1.0.1.war /usr/local/tomcat/webapps/

# Allow the Tomcat runtime user to write to required directories
RUN chown -R 33:33 \
    /usr/local/tomcat/webapps \
    /usr/local/tomcat/logs \
    /usr/local/tomcat/temp \
    /usr/local/tomcat/work

# Run Tomcat without root privileges
USER 33:33

EXPOSE 8080

# Check the deployed application context
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
    CMD curl -fsS http://127.0.0.1:8080/taxi-booking-1.0.1/ || exit 1

CMD ["catalina.sh", "run"]
