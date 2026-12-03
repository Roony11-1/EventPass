# Spring Boot 4.1.1 (Spring Framework 7) sobre Java 21.
# Usa el Maven Wrapper del servicio (mvnw + .mvn/wrapper); NO depende del mvn del base image.
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app
COPY .mvn/ .mvn/
COPY mvnw pom.xml ./
# `mvnw` en LF + ejecutable (el wrapper puede llegar con CRLF/sin +x desde checkouts en Windows).
RUN sed -i 's/\r$//' mvnw \
    && chmod +x mvnw \
    && ./mvnw -B -ntp dependency:go-offline
COPY src ./src
RUN ./mvnw -B -ntp package -DskipTests

FROM eclipse-temurin:21-jre-jammy
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
EXPOSE 8080
ENV SERVER_PORT=8080
ENTRYPOINT ["java", "-jar", "app.jar"]
