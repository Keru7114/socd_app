const admin = require("firebase-admin");
const logger = require("firebase-functions/logger");
const { onDocumentCreated } = require("firebase-functions/v2/firestore");

admin.initializeApp();

const ANNOUNCEMENT_TOPIC = "announcement_all";
const ANNOUNCEMENT_CHANNEL_ID = "app_announcements";
const SUPPORT_MESSAGE_CHANNEL_ID = "passenger_messages";
const DRIVER_ALERT_CHANNEL_ID = "driver_alerts";
const SUPPORT_CHAT_PREFIX = "support_user_";

function readTrimmedString(value) {
  return typeof value === "string" ? value.trim() : "";
}

function firstNonEmptyString(values) {
  for (const value of values) {
    const normalized = readTrimmedString(value);
    if (normalized) {
      return normalized;
    }
  }

  return "";
}

function normalizeTopicSegment(value) {
  const normalized = readTrimmedString(value)
    .toLowerCase()
    .replace(/[^a-z0-9\-_.~%]+/g, "_")
    .replace(/_+/g, "_")
    .replace(/^_+|_+$/g, "");

  if (!normalized) {
    return "";
  }

  return normalized.slice(0, 120);
}

function supportTopicForUser(userId) {
  const normalized = normalizeTopicSegment(userId);
  return normalized ? `support_user_${normalized}` : "";
}

function driverTopicForFranchise(franchiseNumber) {
  const normalized = normalizeTopicSegment(franchiseNumber);
  return normalized ? `driver_franchise_${normalized}` : "";
}

function stringifyData(data) {
  const entries = Object.entries(data).flatMap(([key, value]) => {
    if (value === undefined || value === null) {
      return [];
    }

    if (typeof value === "string") {
      const normalized = value.trim();
      return normalized ? [[key, normalized]] : [];
    }

    return [[key, String(value)]];
  });

  return Object.fromEntries(entries);
}

function buildTopicMessage({ topic, title, body, type, channelId, data = {} }) {
  return {
    topic,
    notification: {
      title,
      body,
    },
    data: stringifyData({
      type,
      channelId,
      title,
      body,
      ...data,
    }),
    android: {
      priority: "high",
      notification: {
        channelId,
        sound: "default",
        priority: "max",
      },
    },
    apns: {
      payload: {
        aps: {
          sound: "default",
        },
      },
    },
  };
}

async function sendTopicMessage(message) {
  const messageId = await admin.messaging().send(message);
  logger.info("FCM sent successfully.", {
    messageId,
    topic: message.topic,
    channelId: message.data?.channelId,
    type: message.data?.type,
  });
  return messageId;
}

exports.sendAnnouncementNotification = onDocumentCreated(
  "announcement/{announcementId}",
  async (event) => {
    const announcement = event.data?.data();
    if (!announcement) {
      logger.warn("Announcement trigger fired without document data.", {
        params: event.params,
      });
      return;
    }

    const title =
      firstNonEmptyString([announcement.topic, announcement.title]) ||
      "New announcement";
    const body =
      firstNonEmptyString([
        announcement.message,
        announcement.text,
        announcement.body,
      ]) || "A new announcement is available.";

    await sendTopicMessage(
      buildTopicMessage({
        topic: ANNOUNCEMENT_TOPIC,
        title,
        body,
        type: "announcement",
        channelId: ANNOUNCEMENT_CHANNEL_ID,
        data: {
          announcementId: event.params.announcementId,
        },
      }),
    );
  },
);

exports.sendSupportMessageNotification = onDocumentCreated(
  "chats/{chatId}/messages/{messageId}",
  async (event) => {
    const messageData = event.data?.data();
    if (!messageData) {
      logger.warn("Support message trigger fired without document data.", {
        params: event.params,
      });
      return;
    }

    const chatId = readTrimmedString(event.params.chatId);
    if (!chatId.startsWith(SUPPORT_CHAT_PREFIX)) {
      return;
    }

    const userId = chatId.slice(SUPPORT_CHAT_PREFIX.length);
    if (!userId) {
      logger.warn("Support chat id did not contain a target user.", {
        chatId,
      });
      return;
    }

    const senderId = readTrimmedString(messageData.senderId);
    if (senderId === userId) {
      logger.info("Skipping passenger-authored support message notification.", {
        chatId,
        messageId: event.params.messageId,
      });
      return;
    }

    const topic = supportTopicForUser(userId);
    if (!topic) {
      logger.warn("Skipping support message notification due to empty topic.", {
        userId,
        chatId,
      });
      return;
    }

    const body =
      firstNonEmptyString([
        messageData.text,
        messageData.message,
        messageData.body,
      ]) || "You have a new support message.";

    await sendTopicMessage(
      buildTopicMessage({
        topic,
        title: "New message from Safe Trike Admin",
        body,
        type: "support_message",
        channelId: SUPPORT_MESSAGE_CHANNEL_ID,
        data: {
          chatId,
          messageId: event.params.messageId,
          senderId,
          userId,
        },
      }),
    );
  },
);

exports.sendDriverRatingNotification = onDocumentCreated(
  "driver_ratings/{ratingId}",
  async (event) => {
    const ratingData = event.data?.data();
    if (!ratingData) {
      logger.warn("Driver rating trigger fired without document data.", {
        params: event.params,
      });
      return;
    }

    const franchiseNumber = firstNonEmptyString([ratingData.franchiseNumber]);
    if (!franchiseNumber) {
      logger.warn("Skipping driver rating notification with no franchise.", {
        ratingId: event.params.ratingId,
      });
      return;
    }

    const topic = driverTopicForFranchise(franchiseNumber);
    if (!topic) {
      logger.warn("Skipping driver rating notification due to empty topic.", {
        franchiseNumber,
        ratingId: event.params.ratingId,
      });
      return;
    }

    const passengerName =
      firstNonEmptyString([ratingData.passengerName]) || "A passenger";
    const ratingValue = Number(ratingData.rating);
    const body = Number.isFinite(ratingValue)
      ? `${passengerName} gave you ${ratingValue.toFixed(1)} stars.`
      : `${passengerName} left you a new rating.`;

    await sendTopicMessage(
      buildTopicMessage({
        topic,
        title: "New passenger rating",
        body,
        type: "driver_rating",
        channelId: DRIVER_ALERT_CHANNEL_ID,
        data: {
          ratingId: event.params.ratingId,
          franchiseNumber,
          passengerId: firstNonEmptyString([ratingData.passengerId]),
          passengerName,
          rating: Number.isFinite(ratingValue)
            ? ratingValue.toFixed(1)
            : "",
        },
      }),
    );
  },
);
