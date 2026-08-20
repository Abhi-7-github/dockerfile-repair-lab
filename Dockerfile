# Use lightweight Node.js 18 Alpine base image
FROM node:18-alpine

# Set working directory inside container
WORKDIR /usr/src/app

# Copy package dependency definitions first for optimal layer caching
COPY package*.json ./

# Install production dependencies cleanly using npm ci
RUN npm ci --only=production

# Copy remaining application source files
COPY . .

# Expose port application listens on
EXPOSE 8080

# Specify container startup command
CMD ["npm", "start"]
