# Etapa 1: instala solo las dependencias de produccion
FROM public.ecr.aws/docker/library/node:24-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund

# Etapa 2: imagen final sin npm ni usuario root
FROM public.ecr.aws/docker/library/node:24-alpine
RUN apk upgrade --no-cache \
 && rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx
WORKDIR /app
ENV NODE_ENV=production
COPY --from=deps /app/node_modules ./node_modules
COPY package.json VERSION ./
COPY src ./src

# La version queda grabada en la imagen; si no se indica, sale del archivo VERSION
ARG APP_VERSION=""
ENV APP_VERSION=${APP_VERSION}

# UID numerico del usuario "node", requerido por runAsNonRoot
USER 1000
EXPOSE 3000
CMD ["/bin/sh", "-c", "export APP_VERSION=\"${APP_VERSION:-$(cat VERSION)}\"; exec node src/server.js"]
