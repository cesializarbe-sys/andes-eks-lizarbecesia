# Etapa 1: minifica los archivos estaticos
FROM public.ecr.aws/docker/library/node:24-alpine AS build
WORKDIR /build
COPY src ./src
RUN mkdir dist \
 && cp src/index.html dist/ \
 && npx --yes esbuild@0.25.12 src/app.js --minify --charset=utf8 --outfile=dist/app.js \
 && npx --yes esbuild@0.25.12 src/styles.css --minify --outfile=dist/styles.css

# Etapa 2: Nginx sin root (UID 101, puerto 8080)
FROM public.ecr.aws/nginx/nginx-unprivileged:stable-alpine
USER root
RUN apk upgrade --no-cache
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /build/dist /usr/share/nginx/html
USER 101
EXPOSE 8080
